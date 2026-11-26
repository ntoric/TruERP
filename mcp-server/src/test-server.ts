/**
 * Integration tests for the TruERP MCP server. Runs entirely locally against
 * an in-process fake TruERP backend — never against a real deployment.
 *
 *   npm test
 */
import assert from "node:assert/strict";
import http from "node:http";
import type { AddressInfo } from "node:net";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { SSEClientTransport } from "@modelcontextprotocol/sdk/client/sse.js";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { registerAllTools } from "./tools/index.js";
import { TrueRPClient } from "./client.js";
import { startHttpServer } from "./server-http.js";
import { PRESETS, toolJsonFor } from "./registry.js";

// ---------------------------------------------------------------------------
// Fake TruERP backend
// ---------------------------------------------------------------------------

const USERS: Record<string, { sub: string; store_id: string }> = {
  "good-token": { sub: "11111111-1111-1111-1111-111111111111", store_id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" },
  "other-token": { sub: "22222222-2222-2222-2222-222222222222", store_id: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb" },
  "customer-agent-token": { sub: "44444444-4444-4444-4444-444444444444", store_id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" },
  "staff-agent-token": { sub: "55555555-5555-5555-5555-555555555555", store_id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" },
  "staff-meena": { sub: "66666666-6666-6666-6666-666666666666", store_id: "cccccccc-cccc-cccc-cccc-cccccccccccc" },
};
const linkedChats = new Set<string>();
const PORTAL_TOKEN = "portal-ramesh";
let exchanges = 0;
const INVOICE_ID = "33333333-3333-3333-3333-333333333333";
const seen: { method: string; url: string; headers: http.IncomingHttpHeaders; body: Buffer }[] = [];
let telegram: Record<string, unknown> = { enabled: true, bot_token: "12345:****", owner_chat_ids: "1001", send_for_pos: true };

function startFakeBackend(): Promise<http.Server> {
  const srv = http.createServer((req, res) => {
    const chunks: Buffer[] = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => {
      const body = Buffer.concat(chunks);
      seen.push({ method: req.method!, url: req.url!, headers: req.headers, body });
      const url = new URL(req.url!, "http://x");
      const send = (status: number, data: unknown, type = "application/json") => {
        res.writeHead(status, { "Content-Type": type });
        res.end(typeof data === "string" || Buffer.isBuffer(data) ? data : JSON.stringify(data));
      };
      const token = (req.headers.authorization || "").replace(/^Bearer /, "");
      const p = url.pathname;

      if (p === "/health") return send(200, { status: "ok" });
      if (p === "/api/v1/oauth/register" && req.method === "POST") return send(201, { client_id: "dcr_test", echo: JSON.parse(body.toString() || "{}") });
      if (p === "/api/v1/oauth/token" && req.method === "POST") return send(200, { access_token: "good-token", token_type: "Bearer", expires_in: 3600 });
      if (p === "/api/v1/oauth/authorize") {
        res.writeHead(200, { "Content-Type": "text/html", "X-Frame-Options": "DENY" });
        return res.end(`<form method="POST" action=""><input name="client_id" value="${url.searchParams.get("client_id")}"></form>`);
      }
      // Customer portal API: only the per-customer portal token works here.
      if (p.startsWith("/api/v1/portal/")) {
        if (token !== PORTAL_TOKEN) return send(401, { error: "Invalid or expired portal session" });
        if (p === "/api/v1/portal/me") return send(200, { id: "p-ramesh", name: "Ramesh Traders", balance: 4200 });
        if (p === "/api/v1/portal/invoices") return send(200, [{ id: "inv-r1", invoice_number: "INV-R1", total_amount: 4200, status: url.searchParams.get("status") || "unpaid" }]);
        if (p === "/api/v1/portal/tickets" && req.method === "POST") return send(201, { id: "t1", ...JSON.parse(body.toString()) });
        return send(404, { error: "not found" });
      }
      if (!USERS[token]) return send(401, { error: "Invalid or expired token" });
      if (p === "/api/v1/oauth/customer-token" && req.method === "POST") {
        if (token !== "customer-agent-token") return send(403, { error: "insufficient_scope" });
        exchanges++;
        const b = JSON.parse(body.toString() || "{}");
        if (b.phone === "+919876543210") return send(200, { access_token: PORTAL_TOKEN, token_type: "Bearer", expires_in: 900, customer: { id: "p-ramesh", name: "Ramesh Traders" } });
        if (b.phone === "+919000000001") return send(409, { error: "customer_ambiguous" });
        return send(404, { error: "customer_not_found" });
      }

      if (p.startsWith("/api/v1/oauth/staff-")) {
        if (token !== "staff-agent-token") return send(403, { error: "insufficient_scope" });
        const b = JSON.parse(body.toString() || "{}");
        const tg = String(b.telegram_user_id ?? "");
        if (p === "/api/v1/oauth/staff-link") {
          if (String(b.code).toUpperCase() !== "ABCD-EFGH") return send(400, { error: "invalid_code", error_description: "That link code is wrong, already used or expired." });
          linkedChats.add(tg);
          return send(200, { linked: true, access: "write", user: { id: USERS["staff-meena"].sub, name: "Meena Manager", role: "manager" } });
        }
        if (p === "/api/v1/oauth/staff-unlink") return send(200, { unlinked: linkedChats.delete(tg) });
        if (!linkedChats.has(tg)) return send(404, { error: "staff_not_linked" });
        return send(200, {
          access_token: "staff-meena", token_type: "Bearer", expires_in: 900, scope: "read write", access: "write",
          store_id: USERS["staff-meena"].store_id, user: { id: USERS["staff-meena"].sub, name: "Meena Manager", role: "manager" },
        });
      }
      const scopes: Record<string, string> = { "customer-agent-token": "customer", "staff-agent-token": "staff_chat" };
      if (p === "/api/v1/oauth/userinfo") return send(200, { ...USERS[token], role: "owner", scope: scopes[token] ?? "read write" });
      if (p === "/api/v1/invoices" && req.method === "GET") {
        return send(200, {
          invoices: [{ id: INVOICE_ID, invoice_number: "INV-0042", total_amount: 1250.5, status: "paid", date: "2026-11-20T00:00:00Z", party: { name: "Acme Traders" } }],
          total: 1,
          page: Number(url.searchParams.get("page") || 1),
          per_page: Number(url.searchParams.get("per_page") || 0),
        });
      }
      if (p === `/api/v1/invoices/${INVOICE_ID}`) return send(200, { id: INVOICE_ID, invoice_number: "INV-0042", total_amount: 1250.5, status: "paid", party: { name: "Acme Traders" } });
      if (p === "/api/v1/parties") return send(200, { parties: [], total: 0 });
      if (p === "/api/v1/products") return send(200, { products: [], total: 0 });
      if (p === "/api/v1/purchase/bills") return send(500, { error: "boom" });
      if (p === "/api/v1/migration/categories/import/csv") {
        const ct = String(req.headers["content-type"] || "");
        const ok = ct.startsWith("multipart/form-data") && body.toString().includes('name="file"') && body.toString().includes("Name,Description");
        return send(ok ? 200 : 400, ok ? { imported: 2, errors: [] } : { error: "no file uploaded" });
      }
      if (p === "/api/v1/settings/telegram" && req.method === "GET") return send(200, telegram);
      if (p === "/api/v1/settings/telegram" && req.method === "PUT") {
        telegram = { ...JSON.parse(body.toString()) };
        return send(200, telegram);
      }
      if (p === "/api/v1/dashboard/stock-report/pdf") {
        res.writeHead(200, { "Content-Type": "application/pdf", "Content-Disposition": 'attachment; filename="stock_report.pdf"' });
        return res.end(Buffer.from("%PDF-1.4 fake"));
      }
      send(404, { error: "not found", path: p });
    });
  });
  return new Promise((r) => srv.listen(0, "127.0.0.1", () => r(srv)));
}

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

const results: string[] = [];
async function step(name: string, fn: () => Promise<void> | void) {
  await fn();
  results.push(name);
  console.log(`  ✓ ${name}`);
}

function textOf(r: unknown): string {
  const c = (r as { content: { type: string; text?: string }[] }).content;
  return c.filter((x) => x.type === "text").map((x) => x.text).join("\n");
}

async function connect(base: string, query = "", token = "good-token", extra: Record<string, string> = {}) {
  const client = new Client({ name: "test", version: "1.0.0" });
  const transport = new StreamableHTTPClientTransport(new URL(`${base}/mcp${query}`), {
    requestInit: { headers: { Authorization: `Bearer ${token}`, ...extra } },
  });
  await client.connect(transport);
  return { client, transport };
}

function listen(srv: http.Server): Promise<number> {
  return new Promise((r) => {
    if (srv.listening) return r((srv.address() as AddressInfo).port);
    srv.once("listening", () => r((srv.address() as AddressInfo).port));
  });
}

// ---------------------------------------------------------------------------
// tests
// ---------------------------------------------------------------------------

async function run() {
  console.log("TruERP MCP server tests (local fake backend)");
  const backend = await startFakeBackend();
  const apiUrl = `http://127.0.0.1:${(backend.address() as AddressInfo).port}`;

  // ---- registry ----
  const all = new McpServer({ name: "t", version: "1" });
  const names = registerAllTools(all, { api: new TrueRPClient({ baseUrl: apiUrl, token: "x" }) });

  await step(`registers ${names.length} tools with unique names`, () => {
    assert.ok(names.length >= 700, `expected 700+ tools, got ${names.length}`);
    assert.equal(new Set(names).size, names.length);
  });
  await step("tool schemas have no $ref and are objects (Gemini/strict-client safe)", () => {
    for (const n of names) {
      const t = toolJsonFor(n)!;
      const s = JSON.stringify(t.inputSchema);
      assert.ok(!s.includes('"$ref"'), `${n} has $ref`);
      assert.ok(!s.includes('"$schema"'), `${n} has $schema`);
      assert.equal(t.inputSchema.type, "object");
      assert.match(n, /^[a-zA-Z_][a-zA-Z0-9_-]{0,63}$/, `${n} is not a portable tool name`);
    }
  });
  await step("every essentials preset tool exists", () => {
    for (const n of PRESETS.essentials) assert.ok(names.includes(n), `essentials lists unknown tool ${n}`);
  });

  // ---- HTTP server (stateful) ----
  const http1 = startHttpServer({ port: 0, host: "127.0.0.1", config: { baseUrl: apiUrl }, quiet: true, publicUrl: "https://mcp.example.test" });
  const base = `http://127.0.0.1:${await listen(http1)}`;

  try {
    await step("GET /health", async () => {
      const r = await fetch(`${base}/health`);
      const j = (await r.json()) as { status: string };
      assert.equal(j.status, "ok");
    });

    await step("RFC 9728 protected resource metadata", async () => {
      for (const path of ["/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp"]) {
        const j = (await (await fetch(base + path)).json()) as { resource: string; authorization_servers: string[] };
        assert.equal(j.resource, "https://mcp.example.test/mcp");
        assert.deepEqual(j.authorization_servers, ["https://mcp.example.test"]);
      }
    });

    await step("RFC 8414 authorization server metadata (with registration endpoint)", async () => {
      const j = (await (await fetch(`${base}/.well-known/oauth-authorization-server`)).json()) as Record<string, unknown>;
      assert.equal(j.issuer, "https://mcp.example.test");
      assert.equal(j.authorization_endpoint, "https://mcp.example.test/oauth/authorize");
      assert.equal(j.registration_endpoint, "https://mcp.example.test/oauth/register");
      assert.deepEqual(j.code_challenge_methods_supported, ["S256"]);
    });

    await step("/mcp without a token → 401 + WWW-Authenticate resource_metadata", async () => {
      const r = await fetch(`${base}/mcp`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream" },
        body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: {} }),
      });
      assert.equal(r.status, 401);
      assert.match(r.headers.get("www-authenticate") || "", /resource_metadata="https:\/\/mcp\.example\.test\/\.well-known\/oauth-protected-resource"/);
    });

    await step("/mcp with an invalid token → 401 invalid_token", async () => {
      const r = await fetch(`${base}/mcp`, { method: "POST", headers: { Authorization: "Bearer nope", "Content-Type": "application/json" }, body: "{}" });
      assert.equal(r.status, 401);
      assert.match(r.headers.get("www-authenticate") || "", /invalid_token/);
    });

    await step("/sse without a token → 401 (no silent server-credential fallback)", async () => {
      const r = await fetch(`${base}/sse`);
      assert.equal(r.status, 401);
    });

    await step("OAuth proxy: /oauth/register, /oauth/token, /oauth/authorize", async () => {
      const reg = await fetch(`${base}/oauth/register`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ redirect_uris: ["https://x/cb"] }) });
      assert.equal(reg.status, 201);
      assert.equal(((await reg.json()) as { client_id: string }).client_id, "dcr_test");
      const tok = await fetch(`${base}/oauth/token`, { method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: "grant_type=client_credentials" });
      assert.equal(tok.status, 200);
      const page = await fetch(`${base}/oauth/authorize?client_id=abc&response_type=code`);
      assert.equal(page.headers.get("x-frame-options"), "DENY");
      assert.match(await page.text(), /value="abc"/);
    });

    let sessionId = "";
    await step("Streamable HTTP: initialize + essentials toolset + instructions", async () => {
      const { client, transport } = await connect(base, "?toolsets=essentials");
      const tools = await client.listTools();
      assert.equal(tools.tools.length, new Set(PRESETS.essentials).size);
      assert.ok(client.getInstructions()?.includes("INR"));
      sessionId = transport.sessionId!;
      assert.ok(sessionId);

      const r = await client.callTool({ name: "list_invoices", arguments: {} });
      assert.ok(!r.isError, textOf(r));
      const call = seen.filter((s) => s.url.startsWith("/api/v1/invoices?")).pop()!;
      assert.match(call.url, /per_page=25/, "default page size applied");
      assert.equal(call.headers.authorization, "Bearer good-token", "caller's own token is forwarded");
      assert.equal(call.headers["x-store-id"], USERS["good-token"].store_id);

      const s = await client.callTool({ name: "search", arguments: { query: "INV-0042" } });
      const sj = JSON.parse(textOf(s)) as { results: { id: string; title: string }[]; partial_errors?: string[] };
      assert.equal(sj.results[0].id, `invoice:${INVOICE_ID}`);
      assert.match(sj.results[0].title, /INV-0042.*Acme Traders.*₹1,250.50/);
      assert.ok(sj.partial_errors?.some((e) => e.startsWith("bill:")), "partial errors reported, not fatal");

      const f = await client.callTool({ name: "fetch", arguments: { id: `invoice:${INVOICE_ID}` } });
      const fj = JSON.parse(textOf(f)) as { id: string; text: string };
      assert.equal(fj.id, `invoice:${INVOICE_ID}`);
      assert.match(fj.text, /INV-0042/);
      await client.close();
    });

    await step("a session cannot be used with another user's token (403)", async () => {
      const { client, transport } = await connect(base);
      const r = await fetch(`${base}/mcp`, {
        method: "POST",
        headers: {
          Authorization: "Bearer other-token",
          "Mcp-Session-Id": transport.sessionId!,
          "Content-Type": "application/json",
          Accept: "application/json, text/event-stream",
          "Mcp-Protocol-Version": "2025-06-18",
        },
        body: JSON.stringify({ jsonrpc: "2.0", id: 9, method: "tools/list" }),
      });
      assert.equal(r.status, 403);
      await client.close();
    });

    await step("unknown session id → 404 (client re-initializes)", async () => {
      const r = await fetch(`${base}/mcp`, {
        method: "POST",
        headers: { Authorization: "Bearer good-token", "Mcp-Session-Id": "does-not-exist", "Content-Type": "application/json", Accept: "application/json, text/event-stream" },
        body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list" }),
      });
      assert.equal(r.status, 404);
    });

    await step("?readonly=true hides every tool that can change data", async () => {
      const { client } = await connect(base, "?readonly=true");
      const tools = (await client.listTools()).tools;
      assert.ok(tools.length > 200);
      assert.ok(tools.every((t) => t.annotations?.readOnlyHint === true));
      assert.ok(!tools.some((t) => t.name === "create_invoice"));
      await client.close();
    });

    await step("CSV import tools send multipart/form-data", async () => {
      const { client } = await connect(base, "?toolsets=migration");
      const r = await client.callTool({ name: "import_categories_csv", arguments: { csv_data: "Name,Description\nRice,Grains\nOil,Edible" } });
      assert.ok(!r.isError, textOf(r));
      assert.match(textOf(r), /"imported": 2/);
      await client.close();
    });

    await step("settings updates merge: omitted fields kept, masked secrets never echoed", async () => {
      const { client } = await connect(base, "?toolsets=settings");
      const r = await client.callTool({ name: "update_telegram_settings", arguments: { owner_chat_ids: "1001,2002" } });
      assert.ok(!r.isError, textOf(r));
      assert.equal(telegram.owner_chat_ids, "1001,2002");
      assert.equal(telegram.enabled, true, "enabled must not be reset");
      assert.equal(telegram.send_for_pos, true);
      assert.ok(!("bot_token" in telegram), "masked bot_token must not be sent back");
      await client.close();
    });

    await step("download tools return an embedded file resource", async () => {
      const { client } = await connect(base, "?toolsets=reports");
      const r = (await client.callTool({ name: "export_stock_report_pdf", arguments: {} })) as {
        content: { type: string; resource?: { mimeType: string; blob: string; uri: string } }[];
      };
      const res = r.content.find((c) => c.type === "resource")!.resource!;
      assert.equal(res.mimeType, "application/pdf");
      assert.equal(Buffer.from(res.blob, "base64").toString(), "%PDF-1.4 fake");
      assert.match(res.uri, /stock_report\.pdf$/);
      await client.close();
    });

    await step("customer toolset is opt-in (not in the default 'all')", async () => {
      const { client } = await connect(base);
      const tools = (await client.listTools()).tools.map((t) => t.name);
      assert.ok(!tools.includes("my_invoices"));
      await client.close();
    });

    await step("customer toolset: verified identity → only that customer's records", async () => {
      const { client } = await connect(base, "?toolsets=customer", "customer-agent-token");
      const tools = (await client.listTools()).tools;
      assert.equal(tools.length, 10);
      assert.ok(tools.every((t) => "customer_identity" in ((t.inputSchema.properties as Record<string, unknown>) ?? {})));

      // Telegram id not linked → falls through to the verified phone.
      const r = await client.callTool({ name: "my_invoices", arguments: { customer_identity: "telegram:4242,phone:+919876543210", status: "unpaid" } });
      assert.ok(!r.isError, textOf(r));
      assert.match(textOf(r), /INV-R1/);
      const portalCall = seen.filter((x) => x.url.startsWith("/api/v1/portal/invoices")).pop()!;
      assert.equal(portalCall.headers.authorization, `Bearer ${PORTAL_TOKEN}`, "portal token, not the agent token, reaches the portal API");
      assert.equal(portalCall.headers["x-store-id"], undefined);

      const before = exchanges;
      await client.callTool({ name: "my_account", arguments: { customer_identity: "telegram:4242,phone:+919876543210" } });
      assert.equal(exchanges, before, "portal token is cached for the identity");

      const t = await client.callTool({ name: "create_my_support_ticket", arguments: { customer_identity: "phone:+919876543210", subject: "Wrong bill", description: "Item charged twice" } });
      assert.ok(!t.isError && /Wrong bill/.test(textOf(t)), textOf(t));

      const tg = await client.callTool({ name: "my_invoices", arguments: { customer_identity: "telegram:4242" } });
      assert.ok(tg.isError);
      assert.match(textOf(tg), /CUSTOMER_NOT_IDENTIFIED.*Share my phone number/);

      const dup = await client.callTool({ name: "my_invoices", arguments: { customer_identity: "phone:+919000000001" } });
      assert.ok(dup.isError);
      assert.match(textOf(dup), /More than one customer/);

      const junk = await client.callTool({ name: "my_invoices", arguments: { customer_identity: "email:x@y.z" } });
      assert.ok(junk.isError && /CUSTOMER_NOT_IDENTIFIED/.test(textOf(junk)));
      await client.close();
    });

    await step("staff connections cannot use the customer toolset", async () => {
      const { client } = await connect(base, "?toolsets=customer");
      const r = await client.callTool({ name: "my_account", arguments: { customer_identity: "phone:+919876543210" } });
      assert.ok(r.isError);
      assert.match(textOf(r), /not allowed to act for customers/);
      await client.close();
    });

    await step("staff chat: no verified identity (e.g. Goosebot tool sync) → tools listed, calls refused", async () => {
      const { client } = await connect(base, "?toolsets=essentials", "staff-agent-token");
      const tools = (await client.listTools()).tools.map((t) => t.name);
      assert.ok(tools.includes("list_invoices") && tools.includes("link_my_chat") && tools.includes("my_chat_access"));
      const r = await client.callTool({ name: "list_invoices", arguments: {} });
      assert.ok(r.isError && /STAFF_NOT_IDENTIFIED/.test(textOf(r)), textOf(r));
      await client.close();
    });

    await step("staff chat: link with a code, then tools act as that staff member", async () => {
      const chat = { "X-Chat-Identity": "telegram:7001,phone:+919800000001" };
      const { client, transport } = await connect(base, "?toolsets=essentials&readonly=true", "staff-agent-token", chat);
      const names = (await client.listTools()).tools.map((t) => t.name);
      assert.ok(names.includes("link_my_chat"), "link tools stay available on read-only connections");

      let r = await client.callTool({ name: "list_invoices", arguments: {} });
      assert.ok(r.isError && /STAFF_NOT_LINKED/.test(textOf(r)), textOf(r));
      assert.ok(!seen.some((x) => x.url.startsWith("/api/v1/invoices") && x.headers.authorization === "Bearer staff-agent-token"), "agent token never reaches staff APIs");

      r = await client.callTool({ name: "link_my_chat", arguments: { code: "WRONG-123" } });
      assert.ok(r.isError && /wrong, already used or expired/.test(textOf(r)));
      r = await client.callTool({ name: "link_my_chat", arguments: { code: "abcd-efgh" } });
      assert.ok(!r.isError && /Meena Manager \(manager\)/.test(textOf(r)), textOf(r));

      r = await client.callTool({ name: "list_invoices", arguments: {} });
      assert.ok(!r.isError && /INV-0042/.test(textOf(r)), textOf(r));
      const call = seen.filter((x) => x.url.startsWith("/api/v1/invoices")).pop()!;
      assert.equal(call.headers.authorization, "Bearer staff-meena", "the staff member's own token is used");
      assert.equal(call.headers["x-store-id"], USERS["staff-meena"].store_id, "the store the chat was linked in");

      r = await client.callTool({ name: "my_chat_access", arguments: {} });
      assert.match(textOf(r), /Meena Manager/);

      // Another chat can't ride on this session.
      const hijack = await fetch(`${base}/mcp`, {
        method: "POST",
        headers: {
          Authorization: "Bearer staff-agent-token", "X-Chat-Identity": "telegram:9999", "Mcp-Session-Id": transport.sessionId!,
          "Content-Type": "application/json", Accept: "application/json, text/event-stream", "Mcp-Protocol-Version": "2025-06-18",
        },
        body: JSON.stringify({ jsonrpc: "2.0", id: 99, method: "tools/list" }),
      });
      assert.equal(hijack.status, 403);

      r = await client.callTool({ name: "unlink_my_chat", arguments: {} });
      assert.ok(!r.isError && /no longer linked/.test(textOf(r)), textOf(r));
      r = await client.callTool({ name: "list_invoices", arguments: {} });
      assert.ok(r.isError && /STAFF_NOT_LINKED/.test(textOf(r)), "access stops after unlinking");
      await client.close();
    });

    await step("staff chat tools are not offered on normal connections", async () => {
      const { client } = await connect(base);
      const tools = (await client.listTools()).tools.map((t) => t.name);
      assert.ok(!tools.includes("link_my_chat"));
      await client.close();
    });

    await step("legacy HTTP+SSE transport (Goosebot / older clients)", async () => {
      const client = new Client({ name: "sse-test", version: "1.0.0" });
      const transport = new SSEClientTransport(new URL(`${base}/sse?toolsets=essentials`), {
        requestInit: { headers: { Authorization: "Bearer good-token" } },
        eventSourceInit: {
          fetch: (u, init) => fetch(u, { ...init, headers: { ...(init?.headers as Record<string, string>), Authorization: "Bearer good-token" } }),
        },
      });
      await client.connect(transport);
      const tools = await client.listTools();
      assert.equal(tools.tools.length, new Set(PRESETS.essentials).size);
      const r = await client.callTool({ name: "get_invoice", arguments: { id: INVOICE_ID } });
      assert.match(textOf(r), /INV-0042/);
      await client.close();
    });
  } finally {
    http1.close();
  }

  // ---- stateless mode ----
  const http2 = startHttpServer({ port: 0, host: "127.0.0.1", config: { baseUrl: apiUrl }, quiet: true, stateless: true });
  const base2 = `http://127.0.0.1:${await listen(http2)}`;
  try {
    await step("stateless Streamable HTTP (no sticky sessions needed)", async () => {
      const { client } = await connect(base2, "?toolsets=search");
      const tools = await client.listTools();
      assert.deepEqual(tools.tools.map((t) => t.name).sort(), ["fetch", "search"]);
      const r = await client.callTool({ name: "fetch", arguments: { id: `invoice:${INVOICE_ID}` } });
      assert.match(textOf(r), /INV-0042/);
      await client.close();
    });
  } finally {
    http2.close();
    backend.close();
  }

  console.log(`\nAll ${results.length} checks passed.`);
}

run().catch((err) => {
  console.error("\nTest failed:", err);
  process.exit(1);
});
