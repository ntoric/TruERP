#!/usr/bin/env node
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { TrueRPClient, loadConfigFromEnv } from "./client.js";
import { registerAllTools } from "./tools/index.js";
import { startHttpServer } from "./server-http.js";
import { catalogEntries, describeFilter, filterFromEnv, TOOLSET_DESCRIPTIONS } from "./registry.js";
import { SERVER_INSTRUCTIONS, SERVER_NAME, SERVER_VERSION } from "./version.js";

const HELP = `${SERVER_NAME} ${SERVER_VERSION}

Usage: truerp-mcp [--transport stdio|http] [--port 8089] [--host 0.0.0.0] [--stateless]
                  [--list-tools [--json]] [--help]

Transports
  stdio (default)   for local clients that start the server (Claude Desktop, Cursor, Gemini CLI…)
  http              Streamable HTTP at /mcp plus legacy SSE at /sse, with OAuth 2.1
                    ("sse" and "streamable" are accepted as aliases)

Key environment variables (see README for all)
  TRUERP_API_URL           TruERP backend URL (default http://localhost:8088)
  MCP_PUBLIC_URL           public https origin of this server (http mode)
  MCP_TOOLSETS             default toolsets, e.g. "essentials" (default: all)
  MCP_READ_ONLY            true = expose only read-only tools
  TRUERP_EMAIL/PASSWORD    stdio login (or TRUERP_OAUTH_TOKEN / client credentials)
`;

async function main() {
  const config = loadConfigFromEnv();
  const args = process.argv.slice(2);

  let transportMode = (process.env.MCP_TRANSPORT || "stdio").toLowerCase();
  let port = parseInt(process.env.MCP_PORT || process.env.PORT || "8089", 10);
  let host = process.env.MCP_HOST || "0.0.0.0";
  let stateless = ["1", "true", "yes"].includes((process.env.MCP_STATELESS || "").toLowerCase());
  let listTools = false;
  let listJson = false;

  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    const val = () => (arg.includes("=") ? arg.split("=").slice(1).join("=") : args[++i]);
    if (arg === "--help" || arg === "-h") {
      process.stdout.write(HELP);
      return;
    } else if (arg.startsWith("--transport")) transportMode = (val() || "").toLowerCase();
    else if (arg.startsWith("--port")) port = parseInt(val() || "8089", 10);
    else if (arg.startsWith("--host")) host = val() || host;
    else if (arg === "--sse" || arg === "--http") transportMode = "http";
    else if (arg === "--stdio") transportMode = "stdio";
    else if (arg === "--stateless") stateless = true;
    else if (arg === "--list-tools") listTools = true;
    else if (arg === "--json") listJson = true;
  }

  const filter = filterFromEnv();

  if (listTools) {
    const server = new McpServer({ name: SERVER_NAME, version: SERVER_VERSION });
    const names = new Set(registerAllTools(server, { api: new TrueRPClient({ baseUrl: config.baseUrl, token: "unused" }) }, filter));
    const rows = catalogEntries().filter((e) => names.has(e.name));
    if (listJson) {
      process.stdout.write(JSON.stringify({ toolsets: TOOLSET_DESCRIPTIONS, tools: rows }, null, 2) + "\n");
    } else {
      for (const r of rows) process.stdout.write(`${r.toolset.padEnd(20)} ${r.readOnly ? "R " : r.destructive ? "D " : "W "} ${r.name}\n`);
      process.stdout.write(`\n${rows.length} tools (${describeFilter(filter)})  R=read-only W=writes D=destructive\n`);
    }
    return;
  }

  if (["http", "sse", "streamable", "streamable_http", "streamable-http"].includes(transportMode)) {
    const httpServer = startHttpServer({
      port,
      host,
      config,
      stateless,
      filter,
      allowAnonymous: ["1", "true", "yes"].includes((process.env.MCP_ALLOW_ANONYMOUS || "").toLowerCase()),
    });
    const shutdown = (sig: string) => {
      console.error(`${sig} received, closing…`);
      httpServer.close(() => process.exit(0));
      setTimeout(() => process.exit(0), 5000).unref();
    };
    process.on("SIGTERM", () => shutdown("SIGTERM"));
    process.on("SIGINT", () => shutdown("SIGINT"));
    return;
  }

  if (transportMode !== "stdio") {
    console.error(`Unknown transport "${transportMode}". Use stdio or http.`);
    process.exit(2);
  }

  // Stdio transport (default)
  const api = new TrueRPClient(config);
  const server = new McpServer({ name: SERVER_NAME, version: SERVER_VERSION }, { instructions: SERVER_INSTRUCTIONS });
  const names = registerAllTools(server, { api }, filter);

  const transport = new StdioServerTransport();
  await server.connect(transport);

  // Keep stdout clean for the stdio JSON-RPC protocol: log to stderr only.
  console.error(`${SERVER_NAME} ${SERVER_VERSION} running (stdio) — API: ${config.baseUrl} — ${names.length} tools (${describeFilter(filter)})`);
}

main().catch((err) => {
  console.error("Fatal:", err);
  process.exit(1);
});
