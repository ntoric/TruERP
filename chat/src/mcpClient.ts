/**
 * Owns the connection to TruERP's MCP server, which is built into the backend
 * (Streamable HTTP at <TRUERP_API_URL>/mcp).
 *
 * The bearer token is TRUERP_TOKEN, or one obtained by logging in with
 * TRUERP_EMAIL + TRUERP_PASSWORD (+ TRUERP_TOTP_CODE). Tools act as that user,
 * with their role and permissions. TRUERP_STORE_ID picks a store for super
 * admins. On a 401 the client logs in again and reconnects once.
 */
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import type { ToolDef } from "./types.js";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(HERE, "..");
const DOWNLOADS_DIR = path.join(PKG_ROOT, "downloads");

const API_URL = (process.env.TRUERP_API_URL || "http://localhost:8088").replace(/\/+$/, "");
const MCP_URL = process.env.MCP_URL || `${API_URL}/mcp`;

const MAX_TOOL_RESULT_CHARS = Number(process.env.MAX_TOOL_RESULT_CHARS || 40_000);

export type McpStatus = "disconnected" | "connecting" | "connected" | "error";

export interface ToolCallResult {
  text: string;
  isError: boolean;
}

function extForMime(mime?: string): string {
  switch (mime) {
    case "application/pdf":
      return ".pdf";
    case "image/png":
      return ".png";
    case "image/jpeg":
      return ".jpg";
    case "text/csv":
      return ".csv";
    case "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":
      return ".xlsx";
    default:
      return ".bin";
  }
}

async function saveBlob(base64: string, mimeType: string | undefined, hint: string): Promise<string> {
  await mkdir(DOWNLOADS_DIR, { recursive: true });
  const safe = hint.replace(/[^a-zA-Z0-9._-]+/g, "_").slice(-60) || "file";
  const file = path.join(DOWNLOADS_DIR, `${Date.now()}_${safe}${extForMime(mimeType)}`);
  await writeFile(file, Buffer.from(base64, "base64"));
  return file;
}

function isUnauthorized(err: unknown): boolean {
  const e = err as { code?: unknown; message?: unknown } | undefined;
  return e?.code === 401 || /\b401\b|invalid_token|unauthori[sz]ed/i.test(String(e?.message ?? ""));
}

/** A bearer token for the backend: TRUERP_TOKEN, or a fresh login. */
async function fetchToken(): Promise<string> {
  if (process.env.TRUERP_TOKEN) return process.env.TRUERP_TOKEN;
  const email = process.env.TRUERP_EMAIL;
  const password = process.env.TRUERP_PASSWORD;
  if (!email || !password) {
    throw new Error("Set TRUERP_TOKEN, or TRUERP_EMAIL and TRUERP_PASSWORD, so the chat can sign in to TruERP.");
  }
  const res = await fetch(`${API_URL}/api/v1/auth/login`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({ email, password, totp_code: process.env.TRUERP_TOTP_CODE || undefined }),
    signal: AbortSignal.timeout(30_000),
  });
  const body = (await res.json().catch(() => ({}))) as { token?: string; error?: string };
  if (!res.ok || !body.token) {
    throw new Error(`TruERP login failed (${res.status}): ${body.error ?? "no token returned"}`);
  }
  return body.token;
}

export class McpManager {
  private client?: Client;
  private transport?: StreamableHTTPClientTransport;
  private connecting?: Promise<void>;
  private token?: string;
  private tools: ToolDef[] = [];
  status: McpStatus = "disconnected";
  lastError?: string;

  private async connect(): Promise<void> {
    if (!this.token) this.token = await fetchToken();
    const headers: Record<string, string> = { Authorization: `Bearer ${this.token}` };
    if (process.env.TRUERP_STORE_ID) headers["X-Store-ID"] = process.env.TRUERP_STORE_ID;
    const transport = new StreamableHTTPClientTransport(new URL(MCP_URL), { requestInit: { headers } });
    const client = new Client({ name: "truerp-chat", version: "1.0.0" }, { capabilities: {} });
    transport.onclose = () => {
      this.status = "disconnected";
      this.client = undefined;
      this.transport = undefined;
    };
    await client.connect(transport);
    this.client = client;
    this.transport = transport;
    this.status = "connected";
    this.lastError = undefined;
    this.tools = await this.fetchAllTools();
    console.error(`[mcp] connected to ${MCP_URL} — ${this.tools.length} tools`);
  }

  async ensureConnected(): Promise<void> {
    if (this.client && this.status === "connected") return;
    if (this.connecting) return this.connecting;

    this.status = "connecting";
    this.connecting = (async () => {
      try {
        await this.connect();
      } catch (err) {
        // An expired token: sign in again once.
        if (!isUnauthorized(err) || process.env.TRUERP_TOKEN) throw err;
        this.token = undefined;
        await this.connect();
      }
    })();

    try {
      await this.connecting;
    } catch (err) {
      this.status = "error";
      this.lastError = err instanceof Error ? err.message : String(err);
      this.connecting = undefined;
      throw err;
    }
    this.connecting = undefined;
  }

  /** Drop the connection (and token) so the next call reconnects. */
  private async reset(): Promise<void> {
    await this.close();
    this.token = undefined;
  }

  private async fetchAllTools(): Promise<ToolDef[]> {
    if (!this.client) return [];
    const out: ToolDef[] = [];
    let cursor: string | undefined;
    do {
      const res = await this.client.listTools(cursor ? { cursor } : undefined);
      for (const t of res.tools) {
        out.push({
          name: t.name,
          description: t.description,
          inputSchema: (t.inputSchema ?? { type: "object" }) as Record<string, unknown>,
          annotations: t.annotations as Record<string, unknown> | undefined,
        });
      }
      cursor = res.nextCursor;
    } while (cursor);
    return out;
  }

  async listTools(): Promise<ToolDef[]> {
    await this.ensureConnected();
    return this.tools;
  }

  async callTool(name: string, args: Record<string, unknown>): Promise<ToolCallResult> {
    await this.ensureConnected();
    if (!this.client) throw new Error("MCP client not connected");

    let res;
    try {
      res = await this.client.callTool({ name, arguments: args });
    } catch (err) {
      if (!isUnauthorized(err)) throw err;
      // The token expired mid-session: sign in again and retry once. A 401
      // means the backend refused the request, so the tool did not run.
      await this.reset();
      await this.ensureConnected();
      if (!this.client) throw err;
      res = await this.client.callTool({ name, arguments: args });
    }
    const content = (res.content ?? []) as Array<Record<string, unknown>>;
    const texts: string[] = [];

    for (const part of content) {
      if (part.type === "text" && typeof part.text === "string") {
        texts.push(part.text);
      } else if (part.type === "resource") {
        const r = part.resource as Record<string, unknown> | undefined;
        if (r && typeof r.blob === "string" && r.blob) {
          const file = await saveBlob(r.blob, r.mimeType as string | undefined, String(r.uri ?? name));
          texts.push(`[binary ${r.mimeType ?? "data"} saved to ${file}]`);
        } else if (r && typeof r.text === "string") {
          texts.push(r.text);
        }
      } else if (part.type === "image" && typeof part.data === "string") {
        const file = await saveBlob(part.data, part.mimeType as string | undefined, name);
        texts.push(`[image saved to ${file}]`);
      }
    }

    let text = texts.join("\n") || "(empty result)";
    if (text.length > MAX_TOOL_RESULT_CHARS) {
      text = text.slice(0, MAX_TOOL_RESULT_CHARS) + "\n…[truncated]";
    }
    return { text, isError: res.isError === true };
  }

  async close(): Promise<void> {
    try {
      await this.transport?.close();
    } catch {
      /* ignore */
    }
    this.client = undefined;
    this.transport = undefined;
    this.status = "disconnected";
  }
}
