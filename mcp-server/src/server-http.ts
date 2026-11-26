/**
 * HTTP transports for remote MCP clients (ChatGPT, Claude, Gemini, Goosebot…).
 *
 *   POST/GET/DELETE /mcp          Streamable HTTP (MCP 2025-03-26+)   ← use this
 *   GET /sse + POST /messages     legacy HTTP+SSE (MCP 2024-11-05)
 *
 * Authorization (MCP auth spec, OAuth 2.1):
 *   - every MCP request needs "Authorization: Bearer <token>" issued by the
 *     TruERP backend; a missing/invalid token gets 401 with
 *     WWW-Authenticate: Bearer resource_metadata="<base>/.well-known/oauth-protected-resource"
 *   - /.well-known/oauth-protected-resource (RFC 9728) names this server as
 *     its own authorization server; /.well-known/oauth-authorization-server
 *     (RFC 8414) points at /oauth/* on this host, which proxy to the backend
 *     (authorize page, token, dynamic client registration, revoke, userinfo).
 *     So only this one public origin is needed.
 *
 * Each MCP session is bound to the user who opened it; requests on that
 * session with another user's token are refused. Tools call the backend with
 * the caller's own token (refreshed tokens are picked up per request).
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { URL, fileURLToPath } from "node:url";
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { isInitializeRequest } from "@modelcontextprotocol/sdk/types.js";
import { registerAllTools } from "./tools/index.js";
import { TrueRPClient, hasServerCredentials, type ClientConfig } from "./client.js";
import { describeFilter, filterFromEnv, filterFromQuery, type ToolFilter } from "./registry.js";
import { SERVER_INSTRUCTIONS, SERVER_NAME, SERVER_VERSION, STAFF_CHAT_INSTRUCTIONS } from "./version.js";
import type { ChatContext } from "./tools/helpers.js";
import { CHAT_IDENTITY_HEADER, NOT_LINKED_MESSAGE, NO_IDENTITY_MESSAGE, STAFF_CHAT_TOOLS, forgetStaff, resolveStaff } from "./tools/staff_chat.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const SCOPES = ["read", "write", "admin", "erp"];
const MAX_BODY_BYTES = (parseInt(process.env.MCP_MAX_BODY_MB || "30", 10) || 30) * 1024 * 1024;

export interface HttpOptions {
  port: number;
  host: string;
  config: ClientConfig;
  /** Public origin, e.g. https://mcp.example.com (default: from X-Forwarded-* / Host). */
  publicUrl?: string;
  /** Allow MCP requests without a token, using the server's own credentials (single-user/dev only). */
  allowAnonymous?: boolean;
  /** Comma-separated allowed CORS origins, or "*". */
  corsOrigins?: string;
  /** Streamable HTTP without sessions: a fresh server per request (no sticky sessions needed). */
  stateless?: boolean;
  /** Default tool filter (overridable per connection by query string). */
  filter?: ToolFilter;
  /** Idle minutes before a session is closed (default 30). */
  sessionTtlMinutes?: number;
  maxSessions?: number;
  quiet?: boolean;
}

interface Principal {
  sub: string;
  token?: string;
  storeId?: string;
  scope?: string;
  role?: string;
  /** Staff chat connection: the agent's own token and the chat's verified identity. */
  chat?: { agentToken: string; identity: string; linked: boolean };
}

interface Session {
  kind: "streamable" | "sse";
  transport: StreamableHTTPServerTransport | SSEServerTransport;
  server: McpServer;
  client: TrueRPClient;
  sub: string;
  lastSeen: number;
  filter: string;
  chat?: ChatContext;
}

export function startHttpServer(options: HttpOptions): http.Server {
  const { port, host, config } = options;
  const baseFilter = options.filter ?? filterFromEnv();
  const sessions = new Map<string, Session>();
  const ttlMs = (options.sessionTtlMinutes ?? (parseInt(process.env.MCP_SESSION_TTL_MINUTES || "30", 10) || 30)) * 60_000;
  const maxSessions = options.maxSessions ?? (parseInt(process.env.MCP_MAX_SESSIONS || "1000", 10) || 1000);
  const allowAnonymous = Boolean(options.allowAnonymous) && hasServerCredentials(config);
  const corsOrigins = (options.corsOrigins ?? process.env.MCP_CORS_ORIGINS ?? "*")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  const log = (msg: string) => {
    if (!options.quiet) console.error(msg);
  };

  // ---------------------------------------------------------------------------
  // helpers
  // ---------------------------------------------------------------------------

  const publicBase = (req: http.IncomingMessage): string => {
    const fixed = (options.publicUrl ?? process.env.MCP_PUBLIC_URL ?? "").replace(/\/+$/, "");
    if (fixed) return fixed;
    const proto = String(req.headers["x-forwarded-proto"] ?? "").split(",")[0].trim() || "http";
    const fwdHost = String(req.headers["x-forwarded-host"] ?? "").split(",")[0].trim();
    return `${proto}://${fwdHost || req.headers.host || `${host}:${port}`}`;
  };

  const json = (res: http.ServerResponse, status: number, body: unknown, headers: Record<string, string> = {}) => {
    if (res.headersSent) return;
    res.writeHead(status, { "Content-Type": "application/json", "Cache-Control": "no-store", ...headers });
    res.end(JSON.stringify(body));
  };

  const setCors = (req: http.IncomingMessage, res: http.ServerResponse) => {
    const origin = req.headers.origin;
    if (corsOrigins.includes("*")) {
      res.setHeader("Access-Control-Allow-Origin", "*");
    } else if (origin && corsOrigins.includes(origin)) {
      res.setHeader("Access-Control-Allow-Origin", origin);
      res.setHeader("Vary", "Origin");
    }
    res.setHeader("Access-Control-Allow-Methods", "GET, POST, DELETE, OPTIONS");
    res.setHeader(
      "Access-Control-Allow-Headers",
      "Content-Type, Authorization, X-Store-ID, X-Chat-Identity, Accept, Cache-Control, Last-Event-ID, Mcp-Session-Id, Mcp-Protocol-Version",
    );
    res.setHeader("Access-Control-Expose-Headers", "Mcp-Session-Id, Mcp-Protocol-Version, WWW-Authenticate");
    res.setHeader("Access-Control-Max-Age", "600");
  };

  const resourceMetadataUrl = (req: http.IncomingMessage) => `${publicBase(req)}/.well-known/oauth-protected-resource`;

  const unauthorized = (req: http.IncomingMessage, res: http.ServerResponse, error: string, description: string) => {
    json(
      res,
      401,
      { error, error_description: description },
      {
        "WWW-Authenticate": `Bearer realm="truerp-mcp", resource_metadata="${resourceMetadataUrl(req)}", error="${error}", error_description="${description}", scope="${SCOPES.join(" ")}"`,
      },
    );
  };

  // Token → principal cache (validated against the backend's userinfo).
  const tokenCache = new Map<string, { p: Principal; until: number }>();
  const hashToken = (t: string) => crypto.createHash("sha256").update(t).digest("hex");

  const validateToken = async (token: string): Promise<Principal | null> => {
    const key = hashToken(token);
    const hit = tokenCache.get(key);
    if (hit && hit.until > Date.now()) return { ...hit.p, token };
    try {
      const r = await fetch(`${config.baseUrl}/api/v1/oauth/userinfo`, {
        headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
        signal: AbortSignal.timeout(15_000),
      });
      if (!r.ok) {
        tokenCache.delete(key);
        return null;
      }
      const u = (await r.json()) as Record<string, unknown>;
      const p: Principal = {
        sub: String(u.sub ?? u.user_id ?? u.id ?? ""),
        storeId: u.store_id ? String(u.store_id) : undefined,
        scope: u.scope ? String(u.scope) : undefined,
        role: u.role ? String(u.role) : undefined,
      };
      if (!p.sub) return null;
      tokenCache.set(key, { p, until: Date.now() + 60_000 });
      if (tokenCache.size > 10_000) {
        for (const [k, v] of tokenCache) if (v.until < Date.now()) tokenCache.delete(k);
      }
      return { ...p, token };
    } catch (err) {
      throw new Error(`TruERP backend unreachable for token validation: ${err instanceof Error ? err.message : String(err)}`);
    }
  };

  const bearer = (req: http.IncomingMessage, url: URL): string | undefined => {
    const h = req.headers.authorization;
    if (h && /^bearer\s+/i.test(h)) return h.replace(/^bearer\s+/i, "").trim();
    // Query-string tokens are accepted only on the legacy SSE GET, where some
    // clients cannot set headers on EventSource.
    if (url.pathname === "/sse") return url.searchParams.get("access_token") ?? undefined;
    return undefined;
  };

  /** Resolve who is calling; writes the 401 itself and returns null on failure. */
  const authenticate = async (req: http.IncomingMessage, res: http.ServerResponse, url: URL): Promise<Principal | null> => {
    const token = bearer(req, url);
    if (!token) {
      if (allowAnonymous) return { sub: "server-credentials" };
      unauthorized(req, res, "invalid_request", "Authorization required. Sign in with OAuth to connect.");
      return null;
    }
    let p: Principal | null;
    try {
      p = await validateToken(token);
    } catch (err) {
      json(res, 502, { error: "backend_unavailable", error_description: err instanceof Error ? err.message : String(err) });
      return null;
    }
    if (!p) {
      unauthorized(req, res, "invalid_token", "The access token is invalid or expired");
      return null;
    }
    if (p.scope && p.scope.split(/\s+/).includes("staff_chat")) {
      // Staff chat agent: act as the staff member who linked this chat.
      const raw = req.headers[CHAT_IDENTITY_HEADER];
      const identity = String(Array.isArray(raw) ? raw[0] : (raw ?? "")).trim().slice(0, 200);
      let staff;
      try {
        staff = await resolveStaff(config.baseUrl, token, identity);
      } catch (err) {
        json(res, 502, { error: "backend_unavailable", error_description: err instanceof Error ? err.message : String(err) });
        return null;
      }
      // Sessions are bound to the chat (agent + identity), not the linked
      // user, so a chat keeps its session when it links or unlinks.
      const chatKey = crypto.createHash("sha256").update(identity).digest("hex").slice(0, 16);
      return {
        sub: `chat:${p.sub}:${chatKey}`,
        token: staff?.token,
        storeId: staff?.storeId,
        role: staff?.user?.role,
        chat: { agentToken: token, identity, linked: Boolean(staff) },
      };
    }
    return p;
  };

  const storeIdFor = (req: http.IncomingMessage, url: URL, p: Principal): string | undefined => {
    if (p.chat) return p.storeId; // always the store the chat was linked in
    const h = req.headers["x-store-id"];
    if (typeof h === "string" && h.trim()) return h.trim();
    const q = url.searchParams.get("store_id");
    if (q) return q;
    return p.storeId;
  };

  const chatMessage = (p: Principal) => (p.chat ? (p.chat.identity ? NOT_LINKED_MESSAGE : NO_IDENTITY_MESSAGE) : undefined);

  const newClient = (p: Principal, storeId: string | undefined): TrueRPClient => {
    if (p.sub === "server-credentials") return new TrueRPClient({ ...config, storeId: storeId ?? config.storeId });
    return new TrueRPClient({
      baseUrl: config.baseUrl,
      token: p.token,
      storeId,
      fixedToken: true,
      timeoutMs: config.timeoutMs,
      missingTokenMessage: chatMessage(p),
    });
  };

  const newChatContext = (p: Principal): ChatContext | undefined => {
    if (!p.chat) return undefined;
    const holder: ChatContext = {
      agentToken: p.chat.agentToken,
      identity: p.chat.identity,
      reset: () => forgetStaff(holder.agentToken, holder.identity),
    };
    return holder;
  };

  const newMcpServer = (client: TrueRPClient, filter: ToolFilter, chat?: ChatContext) => {
    const server = new McpServer({ name: SERVER_NAME, version: SERVER_VERSION }, { instructions: chat ? STAFF_CHAT_INSTRUCTIONS : SERVER_INSTRUCTIONS });
    // Staff chat connections always get the link tools, even with ?readonly or ?toolsets.
    const f = chat ? { ...filter, always: [...(filter.always ?? []), ...STAFF_CHAT_TOOLS] } : filter;
    const names = registerAllTools(server, { api: client, chat }, f);
    return { server, toolCount: names.length };
  };

  const readJson = (req: http.IncomingMessage): Promise<unknown> =>
    new Promise((resolve, reject) => {
      const chunks: Buffer[] = [];
      let size = 0;
      req.on("data", (c: Buffer) => {
        size += c.length;
        if (size > MAX_BODY_BYTES) {
          reject(Object.assign(new Error("Request body too large"), { status: 413 }));
          req.destroy();
          return;
        }
        chunks.push(c);
      });
      req.on("end", () => {
        const raw = Buffer.concat(chunks).toString("utf-8");
        if (!raw) return resolve(undefined);
        try {
          resolve(JSON.parse(raw));
        } catch {
          reject(Object.assign(new Error("Invalid JSON"), { status: 400 }));
        }
      });
      req.on("error", reject);
    });

  const readRaw = (req: http.IncomingMessage): Promise<Buffer> =>
    new Promise((resolve, reject) => {
      const chunks: Buffer[] = [];
      let size = 0;
      req.on("data", (c: Buffer) => {
        size += c.length;
        if (size > 1024 * 1024) {
          reject(Object.assign(new Error("Request body too large"), { status: 413 }));
          req.destroy();
          return;
        }
        chunks.push(c);
      });
      req.on("end", () => resolve(Buffer.concat(chunks)));
      req.on("error", reject);
    });

  const closeSession = (id: string) => {
    const s = sessions.get(id);
    if (!s) return;
    sessions.delete(id);
    s.transport.close().catch(() => undefined);
    s.server.close().catch(() => undefined);
  };

  const evictIfFull = () => {
    if (sessions.size < maxSessions) return;
    let oldest: [string, Session] | undefined;
    for (const e of sessions) if (!oldest || e[1].lastSeen < oldest[1].lastSeen) oldest = e;
    if (oldest) closeSession(oldest[0]);
  };

  const sweeper = setInterval(() => {
    const cutoff = Date.now() - ttlMs;
    for (const [id, s] of sessions) if (s.lastSeen < cutoff) closeSession(id);
  }, 60_000);
  sweeper.unref();

  /** Check a request on an existing session belongs to its owner; refresh its token. */
  const claimSession = (s: Session, p: Principal, res: http.ServerResponse): boolean => {
    if (s.sub !== p.sub) {
      json(res, 403, { error: "forbidden", error_description: "This MCP session belongs to another user" });
      return false;
    }
    if (p.chat) {
      // The chat may have linked, unlinked or refreshed since the last request.
      if (s.chat) s.chat.agentToken = p.chat.agentToken;
      s.client.setToken(p.token ?? "");
      s.client.setStoreId(p.storeId);
      s.client.setMissingTokenMessage(chatMessage(p));
    } else if (p.token) s.client.setToken(p.token);
    s.lastSeen = Date.now();
    return true;
  };

  // ---------------------------------------------------------------------------
  // OAuth proxy to the backend
  // ---------------------------------------------------------------------------

  const proxy = async (req: http.IncomingMessage, res: http.ServerResponse, target: string, body?: Buffer) => {
    const headers: Record<string, string> = {
      Accept: String(req.headers.accept || "*/*"),
      "X-Forwarded-Host": String(req.headers["x-forwarded-host"] || req.headers.host || ""),
      "X-Forwarded-Proto": String(req.headers["x-forwarded-proto"] || "http"),
    };
    const fwdFor = [req.headers["x-forwarded-for"], req.socket.remoteAddress].filter(Boolean).join(", ");
    if (fwdFor) headers["X-Forwarded-For"] = fwdFor;
    if (req.headers["content-type"]) headers["Content-Type"] = String(req.headers["content-type"]);
    if (req.headers.authorization) headers.Authorization = String(req.headers.authorization);
    if (req.headers["user-agent"]) headers["User-Agent"] = String(req.headers["user-agent"]);
    try {
      const r = await fetch(target, {
        method: req.method,
        headers,
        body: body && body.length ? new Uint8Array(body) : undefined,
        redirect: "manual",
        signal: AbortSignal.timeout(30_000),
      });
      const out: Record<string, string> = {};
      for (const h of ["content-type", "location", "cache-control", "pragma", "www-authenticate", "x-frame-options", "content-security-policy", "referrer-policy"]) {
        const v = r.headers.get(h);
        if (v) out[h] = v;
      }
      const buf = Buffer.from(await r.arrayBuffer());
      res.writeHead(r.status, out);
      res.end(buf);
    } catch (err) {
      json(res, 502, { error: "server_error", error_description: `TruERP OAuth backend unreachable: ${err instanceof Error ? err.message : String(err)}` });
    }
  };

  const authServerMetadata = (req: http.IncomingMessage) => {
    const base = publicBase(req);
    return {
      issuer: base,
      authorization_endpoint: `${base}/oauth/authorize`,
      token_endpoint: `${base}/oauth/token`,
      registration_endpoint: `${base}/oauth/register`,
      revocation_endpoint: `${base}/oauth/revoke`,
      userinfo_endpoint: `${base}/oauth/userinfo`,
      response_types_supported: ["code"],
      response_modes_supported: ["query"],
      grant_types_supported: ["authorization_code", "refresh_token", "client_credentials"],
      token_endpoint_auth_methods_supported: ["client_secret_basic", "client_secret_post", "none"],
      revocation_endpoint_auth_methods_supported: ["client_secret_basic", "client_secret_post", "none"],
      code_challenge_methods_supported: ["S256"],
      scopes_supported: SCOPES,
      service_documentation: `${base}/`,
    };
  };

  const protectedResourceMetadata = (req: http.IncomingMessage, resourcePath: string) => {
    const base = publicBase(req);
    return {
      resource: `${base}${resourcePath}`,
      authorization_servers: [base],
      scopes_supported: SCOPES,
      bearer_methods_supported: ["header"],
      resource_name: "TruERP",
      resource_documentation: `${base}/`,
    };
  };

  // ---------------------------------------------------------------------------
  // request router
  // ---------------------------------------------------------------------------

  const handle = async (req: http.IncomingMessage, res: http.ServerResponse) => {
    setCors(req, res);
    if (req.method === "OPTIONS") {
      res.writeHead(204);
      res.end();
      return;
    }
    const url = new URL(req.url || "/", "http://localhost");
    const p = url.pathname.replace(/\/+$/, "") || "/";

    // ---- health & info ----
    if ((p === "/health" || p === "/healthz") && req.method === "GET") {
      return json(res, 200, {
        status: "ok",
        name: SERVER_NAME,
        version: SERVER_VERSION,
        transports: options.stateless ? ["streamable_http (stateless)", "sse"] : ["streamable_http", "sse"],
        activeSessions: sessions.size,
      });
    }
    if (p === "/ready" && req.method === "GET") {
      try {
        const r = await fetch(`${config.baseUrl}/health`, { signal: AbortSignal.timeout(5000) });
        return json(res, r.ok ? 200 : 503, { status: r.ok ? "ready" : "backend_unhealthy", backend_status: r.status });
      } catch (err) {
        return json(res, 503, { status: "backend_unreachable", error: err instanceof Error ? err.message : String(err) });
      }
    }
    if (p === "/" && req.method === "GET") {
      const base = publicBase(req);
      return json(res, 200, {
        name: SERVER_NAME,
        version: SERVER_VERSION,
        mcp: { streamable_http: `${base}/mcp`, sse: `${base}/sse` },
        oauth: { protected_resource_metadata: `${base}/.well-known/oauth-protected-resource`, authorization_server_metadata: `${base}/.well-known/oauth-authorization-server` },
        connection_options: {
          toolsets: "…/mcp?toolsets=essentials (or a comma list of toolsets; default all)",
          readonly: "…/mcp?readonly=true hides every tool that can change data",
          store_id: "…/mcp?store_id=<uuid> selects a store for super admins",
        },
        default_filter: describeFilter(baseFilter),
      });
    }

    // ---- OAuth metadata ----
    if (req.method === "GET" && p.startsWith("/.well-known/oauth-protected-resource")) {
      const suffix = p.slice("/.well-known/oauth-protected-resource".length) || "/mcp";
      return json(res, 200, protectedResourceMetadata(req, suffix), { "Cache-Control": "public, max-age=300" });
    }
    if (
      req.method === "GET" &&
      (p.startsWith("/.well-known/oauth-authorization-server") || p.startsWith("/.well-known/openid-configuration") || p === "/oauth/.well-known/oauth-authorization-server")
    ) {
      return json(res, 200, authServerMetadata(req), { "Cache-Control": "public, max-age=300" });
    }

    // ---- OAuth proxy ----
    if (p === "/oauth/authorize" && (req.method === "GET" || req.method === "POST")) {
      const target = new URL(`${config.baseUrl}/api/v1/oauth/authorize`);
      url.searchParams.forEach((v, k) => target.searchParams.append(k, v));
      const body = req.method === "POST" ? await readRaw(req) : undefined;
      return proxy(req, res, target.toString(), body);
    }
    const oauthTargets: Record<string, string> = {
      "/oauth/token": "/api/v1/oauth/token",
      "/oauth/register": "/api/v1/oauth/register",
      "/oauth/revoke": "/api/v1/oauth/revoke",
    };
    if (oauthTargets[p] && req.method === "POST") {
      return proxy(req, res, `${config.baseUrl}${oauthTargets[p]}`, await readRaw(req));
    }
    if (p === "/oauth/userinfo" && req.method === "GET") {
      return proxy(req, res, `${config.baseUrl}/api/v1/oauth/userinfo`);
    }

    // ---- ChatGPT Custom GPT Actions schema (secondary integration path) ----
    if (p === "/openapi.json" && req.method === "GET") {
      const apiBase = (process.env.TRUERP_PUBLIC_API_URL || "").replace(/\/+$/, "") || config.baseUrl;
      for (const candidate of [path.resolve(__dirname, "../chatgpt-actions-openapi.json"), path.resolve(__dirname, "../../chatgpt-actions-openapi.json")]) {
        if (fs.existsSync(candidate)) {
          const raw = fs.readFileSync(candidate, "utf-8").replaceAll("https://YOUR_API_DOMAIN", apiBase);
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(raw);
          return;
        }
      }
      return json(res, 404, { error: "openapi.json not found" });
    }

    // ---- Streamable HTTP ----
    if (p === "/mcp") {
      if (!["POST", "GET", "DELETE"].includes(req.method || "")) {
        return json(res, 405, { error: "method_not_allowed" }, { Allow: "GET, POST, DELETE" });
      }
      const principal = await authenticate(req, res, url);
      if (!principal) return;
      const filter = filterFromQuery(baseFilter, url.searchParams);
      const storeId = storeIdFor(req, url, principal);

      if (options.stateless) {
        if (req.method !== "POST") return json(res, 405, { error: "method_not_allowed", error_description: "Stateless mode only accepts POST" }, { Allow: "POST" });
        const body = await readJson(req);
        const client = newClient(principal, storeId);
        const { server } = newMcpServer(client, filter, newChatContext(principal));
        const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true });
        res.on("close", () => {
          transport.close().catch(() => undefined);
          server.close().catch(() => undefined);
        });
        await server.connect(transport);
        await transport.handleRequest(req, res, body);
        return;
      }

      const sid = req.headers["mcp-session-id"];
      const sessionId = Array.isArray(sid) ? sid[0] : sid;

      if (sessionId) {
        const s = sessions.get(sessionId);
        if (!s || s.kind !== "streamable") {
          return json(res, 404, { jsonrpc: "2.0", error: { code: -32001, message: "Session not found or expired. Re-initialize." }, id: null });
        }
        if (!claimSession(s, principal, res)) return;
        const body = req.method === "POST" ? await readJson(req) : undefined;
        await (s.transport as StreamableHTTPServerTransport).handleRequest(req, res, body);
        return;
      }

      if (req.method !== "POST") {
        return json(res, 400, { jsonrpc: "2.0", error: { code: -32000, message: "Mcp-Session-Id header required" }, id: null });
      }
      const body = await readJson(req);
      const isInit = Array.isArray(body) ? body.some((m) => isInitializeRequest(m)) : isInitializeRequest(body);
      if (!isInit) {
        return json(res, 400, { jsonrpc: "2.0", error: { code: -32000, message: "No session: send initialize first" }, id: null });
      }

      evictIfFull();
      const client = newClient(principal, storeId);
      const chat = newChatContext(principal);
      const { server, toolCount } = newMcpServer(client, filter, chat);
      let transport!: StreamableHTTPServerTransport;
      transport = new StreamableHTTPServerTransport({
        sessionIdGenerator: () => crypto.randomUUID(),
        onsessioninitialized: (id) => {
          sessions.set(id, { kind: "streamable", transport, server, client, sub: principal.sub, lastSeen: Date.now(), filter: describeFilter(filter), chat });
          log(`[mcp] session ${id.slice(0, 8)} opened (streamable, user ${principal.sub.slice(0, 8)}, ${toolCount} tools, ${describeFilter(filter)})`);
        },
        onsessionclosed: (id) => {
          sessions.delete(id);
        },
      });
      transport.onclose = () => {
        if (transport.sessionId) sessions.delete(transport.sessionId);
      };
      await server.connect(transport);
      await transport.handleRequest(req, res, body);
      return;
    }

    // ---- legacy HTTP+SSE ----
    if (p === "/sse" && req.method === "GET") {
      const principal = await authenticate(req, res, url);
      if (!principal) return;
      evictIfFull();
      const filter = filterFromQuery(baseFilter, url.searchParams);
      const client = newClient(principal, storeIdFor(req, url, principal));
      const chat = newChatContext(principal);
      const { server, toolCount } = newMcpServer(client, filter, chat);
      const transport = new SSEServerTransport("/messages", res);
      const id = transport.sessionId;
      sessions.set(id, { kind: "sse", transport, server, client, sub: principal.sub, lastSeen: Date.now(), filter: describeFilter(filter), chat });
      transport.onclose = () => sessions.delete(id);
      res.on("close", () => closeSession(id));
      // Keep proxies from timing out an idle stream.
      const ping = setInterval(() => {
        if (!res.writableEnded) res.write(": ping\n\n");
      }, 25_000);
      ping.unref();
      res.on("close", () => clearInterval(ping));
      log(`[mcp] session ${id.slice(0, 8)} opened (sse, user ${principal.sub.slice(0, 8)}, ${toolCount} tools, ${describeFilter(filter)})`);
      await server.connect(transport);
      return;
    }
    if (p === "/messages" && req.method === "POST") {
      const id = url.searchParams.get("sessionId");
      const s = id ? sessions.get(id) : undefined;
      if (!id) return json(res, 400, { error: "Missing sessionId parameter" });
      if (!s || s.kind !== "sse") return json(res, 404, { error: "Session not found or expired" });
      // The SSE session was authenticated when the stream opened; a token on
      // this request (if any) must belong to the same user.
      const token = bearer(req, url);
      if (token) {
        const principal = await authenticate(req, res, url);
        if (!principal || !claimSession(s, principal, res)) return;
      } else {
        s.lastSeen = Date.now();
      }
      await (s.transport as SSEServerTransport).handlePostMessage(req, res);
      return;
    }

    json(res, 404, { error: "Not found", path: p });
  };

  const httpServer = http.createServer((req, res) => {
    const started = Date.now();
    res.on("finish", () => {
      if (req.url?.startsWith("/health")) return;
      log(`[http] ${req.method} ${(req.url || "/").split("?")[0]} ${res.statusCode} ${Date.now() - started}ms`);
    });
    handle(req, res).catch((err: unknown) => {
      const status = (err as { status?: number }).status ?? 500;
      if (status >= 500) console.error("[http] handler error:", err);
      json(res, status, { error: status === 500 ? "server_error" : "bad_request", error_description: err instanceof Error ? err.message : String(err) });
    });
  });
  // SSE / streaming responses can stay open for a long time.
  httpServer.requestTimeout = 0;
  httpServer.headersTimeout = 65_000;
  httpServer.keepAliveTimeout = 61_000;

  httpServer.on("close", () => {
    clearInterval(sweeper);
    for (const id of [...sessions.keys()]) closeSession(id);
  });

  httpServer.listen(port, host, () => {
    log(`${SERVER_NAME} ${SERVER_VERSION} listening on http://${host}:${port}`);
    log(`  Streamable HTTP: /mcp   Legacy SSE: /sse   Health: /health   Ready: /ready`);
    log(`  OAuth metadata:  /.well-known/oauth-protected-resource, /.well-known/oauth-authorization-server`);
    log(`  TruERP API:      ${config.baseUrl}`);
    log(`  Public URL:      ${options.publicUrl || process.env.MCP_PUBLIC_URL || "(from Host / X-Forwarded-* headers)"}`);
    log(`  Default tools:   ${describeFilter(baseFilter)}${options.stateless ? "  (stateless)" : ""}`);
    if (options.allowAnonymous && !allowAnonymous) log("  MCP_ALLOW_ANONYMOUS ignored: no server credentials configured");
    if (allowAnonymous) log("  WARNING: anonymous MCP access is ON — requests without a token use the server's own credentials");
  });

  return httpServer;
}
