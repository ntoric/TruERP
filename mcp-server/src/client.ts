/**
 * REST client for the TruERP backend.
 *
 * Authentication, in order of preference:
 *   1. a bearer token handed in by the MCP client (HTTP transport) or
 *      TRUERP_OAUTH_TOKEN / TRUERP_TOKEN (stdio),
 *   2. the OAuth refresh_token grant,
 *   3. the OAuth client_credentials grant (client must be bound to a user),
 *   4. the OAuth password grant, then the legacy /api/v1/auth/login.
 *
 * In HTTP mode each MCP session gets a client with `fixedToken: true`: it only
 * ever uses the caller's token and never falls back to server credentials.
 *
 * Store scoping for super-admin users is done through the X-Store-ID header.
 */

import { SERVER_NAME, SERVER_VERSION } from "./version.js";

export interface ClientConfig {
  baseUrl: string;
  email?: string;
  password?: string;
  totpCode?: string;
  token?: string;
  storeId?: string;

  // OAuth 2.0 configuration
  oauthToken?: string;
  oauthClientId?: string;
  oauthClientSecret?: string;
  oauthRefreshToken?: string;
  oauthTokenUrl?: string;
  oauthScopes?: string;

  /** Only use the given token; never re-authenticate with other credentials. */
  fixedToken?: boolean;
  /** With fixedToken: the error tools show when there is no token at all. */
  missingTokenMessage?: string;
  /** Per-request timeout in ms (default 60 000). */
  timeoutMs?: number;
}

export class ApiError extends Error {
  constructor(
    public status: number,
    public statusText: string,
    public body: unknown,
    public url: string,
  ) {
    super(`API ${status} ${statusText} on ${url}: ${summarize(body)}`);
    this.name = "ApiError";
  }
}

function summarize(body: unknown): string {
  const s = typeof body === "string" ? body : JSON.stringify(body);
  if (!s) return "(empty body)";
  return s.length > 800 ? s.slice(0, 800) + "…" : s;
}

export function loadConfigFromEnv(): ClientConfig {
  const baseUrl = (process.env.TRUERP_API_URL || "http://localhost:8088").replace(/\/+$/, "");
  return {
    baseUrl,
    email: process.env.TRUERP_EMAIL,
    password: process.env.TRUERP_PASSWORD,
    totpCode: process.env.TRUERP_TOTP_CODE,
    token: process.env.TRUERP_TOKEN || process.env.TRUERP_OAUTH_TOKEN,
    storeId: process.env.TRUERP_STORE_ID,
    oauthToken: process.env.TRUERP_OAUTH_TOKEN,
    oauthClientId: process.env.TRUERP_OAUTH_CLIENT_ID || process.env.TRUERP_CLIENT_ID,
    oauthClientSecret: process.env.TRUERP_OAUTH_CLIENT_SECRET || process.env.TRUERP_CLIENT_SECRET,
    oauthRefreshToken: process.env.TRUERP_OAUTH_REFRESH_TOKEN,
    oauthTokenUrl: process.env.TRUERP_OAUTH_TOKEN_URL || `${baseUrl}/api/v1/oauth/token`,
    oauthScopes: process.env.TRUERP_OAUTH_SCOPES || "read write admin erp",
    timeoutMs: parseInt(process.env.TRUERP_TIMEOUT_MS || "60000", 10) || 60000,
  };
}

/** True when the config holds credentials the server could log in with itself. */
export function hasServerCredentials(cfg: ClientConfig): boolean {
  return Boolean(
    cfg.token || cfg.oauthToken || cfg.oauthRefreshToken || (cfg.email && cfg.password) || (cfg.oauthClientId && cfg.oauthClientSecret),
  );
}

const USER_AGENT = `${SERVER_NAME}/${SERVER_VERSION}`;

interface TokenResponse {
  access_token?: string;
  refresh_token?: string;
  error?: string;
  error_description?: string;
}

export interface UploadFile {
  /** Multipart field name (backend usually expects "file"). */
  field: string;
  fileName: string;
  mimeType: string;
  data: Buffer;
}

export class TrueRPClient {
  private token?: string;
  private refreshToken?: string;
  private loginPromise?: Promise<string>;

  constructor(private cfg: ClientConfig) {
    this.token = cfg.oauthToken || cfg.token;
    this.refreshToken = cfg.oauthRefreshToken;
  }

  get baseUrl(): string {
    return this.cfg.baseUrl;
  }

  get currentToken(): string | undefined {
    return this.token;
  }

  setToken(token: string, refreshToken?: string) {
    this.token = token;
    if (refreshToken) {
      this.refreshToken = refreshToken;
    }
  }

  setMissingTokenMessage(message: string | undefined) {
    this.cfg.missingTokenMessage = message;
  }

  setStoreId(storeId: string | undefined) {
    this.cfg.storeId = storeId;
  }

  private clientId(): string {
    return this.cfg.oauthClientId || "truerp-mcp-client";
  }

  private clientSecret(): string | undefined {
    if (this.cfg.oauthClientSecret) return this.cfg.oauthClientSecret;
    // The seeded development client; production installs set
    // OAUTH_MCP_CLIENT_SECRET on the backend and TRUERP_OAUTH_CLIENT_SECRET here.
    return this.cfg.oauthClientId ? undefined : "truerp-mcp-secret";
  }

  private async tokenRequest(params: Record<string, string>): Promise<TokenResponse | undefined> {
    const tokenUrl = this.cfg.oauthTokenUrl || `${this.cfg.baseUrl}/api/v1/oauth/token`;
    const body = new URLSearchParams(params);
    const res = await fetch(tokenUrl, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded", Accept: "application/json", "User-Agent": USER_AGENT },
      body: body.toString(),
      signal: AbortSignal.timeout(this.cfg.timeoutMs ?? 60000),
    });
    const data = (await res.json().catch(() => ({}))) as TokenResponse;
    if (res.ok && data.access_token) return data;
    if (data.error) console.error(`OAuth ${params.grant_type} grant failed: ${data.error} ${data.error_description ?? ""}`);
    return undefined;
  }

  private adopt(data: TokenResponse): string {
    this.token = data.access_token!;
    if (data.refresh_token) this.refreshToken = data.refresh_token;
    return this.token;
  }

  /** Authenticate via OAuth 2.0 grants or legacy /api/v1/auth/login. */
  private async authenticate(): Promise<string> {
    if (this.cfg.fixedToken) {
      if (!this.token && this.cfg.missingTokenMessage) throw new Error(this.cfg.missingTokenMessage);
      throw new ApiError(401, "Unauthorized", "The access token was rejected or has expired. Reconnect to refresh it.", "/api/v1/oauth/token");
    }
    if (!this.loginPromise) {
      this.loginPromise = (async () => {
        const secret = this.clientSecret();
        const withClient = (p: Record<string, string>) => {
          p.client_id = this.clientId();
          if (secret) p.client_secret = secret;
          return p;
        };

        // 1. Refresh token
        if (this.refreshToken) {
          const data = await this.tokenRequest(withClient({ grant_type: "refresh_token", refresh_token: this.refreshToken })).catch(() => undefined);
          if (data) return this.adopt(data);
        }

        // 2. Client credentials (needs an explicitly configured, user-bound client)
        if (this.cfg.oauthClientId && this.cfg.oauthClientSecret && !(this.cfg.email && this.cfg.password)) {
          const data = await this.tokenRequest({
            grant_type: "client_credentials",
            client_id: this.cfg.oauthClientId,
            client_secret: this.cfg.oauthClientSecret,
            scope: this.cfg.oauthScopes || "read write",
          }).catch(() => undefined);
          if (data) return this.adopt(data);
        }

        // 3. Password grant, then legacy login
        if (this.cfg.email && this.cfg.password) {
          const p = withClient({
            grant_type: "password",
            username: this.cfg.email,
            password: this.cfg.password,
            scope: this.cfg.oauthScopes || "read write admin erp",
          });
          if (this.cfg.totpCode) p.totp_code = this.cfg.totpCode;
          const data = await this.tokenRequest(p).catch(() => undefined);
          if (data) return this.adopt(data);

          const res = await fetch(`${this.cfg.baseUrl}/api/v1/auth/login`, {
            method: "POST",
            headers: { "Content-Type": "application/json", "User-Agent": USER_AGENT },
            body: JSON.stringify({
              email: this.cfg.email,
              password: this.cfg.password,
              totp_code: this.cfg.totpCode || undefined,
            }),
            signal: AbortSignal.timeout(this.cfg.timeoutMs ?? 60000),
          });
          const body = await res.json().catch(() => ({}));
          if (!res.ok) {
            throw new ApiError(res.status, res.statusText, body, "/api/v1/auth/login");
          }
          const token = (body as { token?: string }).token;
          if (!token) throw new Error("Login succeeded but no token was returned");
          this.token = token;
          return token;
        }

        throw new Error(
          "Not authenticated. Configure TRUERP_OAUTH_TOKEN / TRUERP_TOKEN, a refresh token (TRUERP_OAUTH_REFRESH_TOKEN), " +
            "user-bound OAuth client credentials (TRUERP_OAUTH_CLIENT_ID + TRUERP_OAUTH_CLIENT_SECRET), or login credentials (TRUERP_EMAIL + TRUERP_PASSWORD).",
        );
      })().finally(() => {
        this.loginPromise = undefined;
      });
    }
    return this.loginPromise;
  }

  private async authToken(): Promise<string> {
    if (this.token) return this.token;
    return this.authenticate();
  }

  private headers(token: string): Record<string, string> {
    const h: Record<string, string> = {
      Authorization: `Bearer ${token}`,
      Accept: "application/json",
      "User-Agent": USER_AGENT,
    };
    if (this.cfg.storeId) h["X-Store-ID"] = this.cfg.storeId;
    return h;
  }

  private buildUrl(path: string, query?: Record<string, unknown>): URL {
    const url = new URL(this.cfg.baseUrl + path);
    if (query) {
      for (const [k, v] of Object.entries(query)) {
        if (v === undefined || v === null || v === "") continue;
        if (Array.isArray(v)) {
          for (const item of v) url.searchParams.append(k, String(item));
        } else if (typeof v === "object") {
          url.searchParams.set(k, JSON.stringify(v));
        } else {
          url.searchParams.set(k, String(v));
        }
      }
    }
    return url;
  }

  private async parse(res: Response, path: string): Promise<unknown> {
    const contentType = res.headers.get("content-type") || "";
    let data: unknown;
    if (contentType.includes("application/json")) {
      data = await res.json().catch(() => ({}));
    } else {
      data = await res.text();
    }
    if (!res.ok) {
      throw new ApiError(res.status, res.statusText, data, path);
    }
    return data;
  }

  /**
   * Perform an API request. On 401, drops token, re-authenticates once and retries.
   */
  async request(
    method: string,
    path: string,
    opts: { query?: Record<string, unknown>; body?: unknown } = {},
    retry = true,
  ): Promise<unknown> {
    const token = await this.authToken();
    const url = this.buildUrl(path, opts.query);
    const init: RequestInit = {
      method,
      headers: this.headers(token),
      signal: AbortSignal.timeout(this.cfg.timeoutMs ?? 60000),
    };
    if (opts.body !== undefined) {
      (init.headers as Record<string, string>)["Content-Type"] = "application/json";
      init.body = JSON.stringify(opts.body);
    }

    const res = await fetch(url, init);
    if (res.status === 401 && retry && !this.cfg.fixedToken) {
      this.token = undefined;
      return this.request(method, path, opts, false);
    }
    return this.parse(res, path);
  }

  get(path: string, query?: Record<string, unknown>) {
    return this.request("GET", path, { query });
  }
  post(path: string, body?: unknown, query?: Record<string, unknown>) {
    return this.request("POST", path, { body, query });
  }
  put(path: string, body?: unknown) {
    return this.request("PUT", path, { body });
  }
  patch(path: string, body?: unknown) {
    return this.request("PATCH", path, { body });
  }
  del(path: string, query?: Record<string, unknown>) {
    return this.request("DELETE", path, { query });
  }

  /** POST a multipart/form-data request (file uploads, CSV imports). */
  async upload(path: string, fields: Record<string, unknown>, files: UploadFile[], method = "POST", retry = true): Promise<unknown> {
    const token = await this.authToken();
    const form = new FormData();
    for (const [k, v] of Object.entries(fields)) {
      if (v === undefined || v === null || v === "") continue;
      form.append(k, typeof v === "object" ? JSON.stringify(v) : String(v));
    }
    for (const f of files) {
      form.append(f.field, new Blob([new Uint8Array(f.data)], { type: f.mimeType }), f.fileName);
    }
    const res = await fetch(this.buildUrl(path), {
      method,
      headers: this.headers(token),
      body: form,
      signal: AbortSignal.timeout(Math.max(this.cfg.timeoutMs ?? 60000, 300000)),
    });
    if (res.status === 401 && retry && !this.cfg.fixedToken) {
      this.token = undefined;
      return this.upload(path, fields, files, method, false);
    }
    return this.parse(res, path);
  }

  /** Download a binary endpoint (e.g. PDF) and return base64 + mime type. */
  async download(
    path: string,
    query?: Record<string, unknown>,
    opts: { method?: string; body?: unknown } = {},
    retry = true,
  ): Promise<{ base64: string; mimeType: string; fileName?: string; bytes: number }> {
    const token = await this.authToken();
    const headers = this.headers(token);
    headers.Accept = "*/*";
    const init: RequestInit = { method: opts.method || "GET", headers, signal: AbortSignal.timeout(Math.max(this.cfg.timeoutMs ?? 60000, 120000)) };
    if (opts.body !== undefined) {
      headers["Content-Type"] = "application/json";
      init.body = JSON.stringify(opts.body);
    }
    const res = await fetch(this.buildUrl(path, query), init);
    if (res.status === 401 && retry && !this.cfg.fixedToken) {
      this.token = undefined;
      return this.download(path, query, opts, false);
    }
    if (!res.ok) {
      const text = await res.text().catch(() => "");
      throw new ApiError(res.status, res.statusText, text, path);
    }
    const buf = Buffer.from(await res.arrayBuffer());
    const mimeType = res.headers.get("content-type")?.split(";")[0] || "application/octet-stream";
    const disp = res.headers.get("content-disposition") || "";
    const m = /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(disp);
    return { base64: buf.toString("base64"), mimeType, fileName: m ? decodeURIComponent(m[1]) : undefined, bytes: buf.length };
  }
}
