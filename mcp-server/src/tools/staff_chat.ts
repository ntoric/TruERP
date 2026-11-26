import crypto from "node:crypto";
import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { asError, asResult, type Ctx } from "./helpers.js";
import { parseIdentity } from "./customer.js";

/**
 * Staff chat mode — owners, managers and staff use TruERP from WhatsApp or
 * Telegram through an agent platform such as Goosebot.
 *
 * The agent connects with an OAuth client whose only scope is "staff_chat" and
 * sends the chat's channel-verified identity in the X-Chat-Identity header on
 * every request (Goosebot: header X-Chat-Identity = {{contact.verified_identity}}).
 * A staff member links their chat once by sending a one-time code from their
 * logged-in TruERP account (Profile → Chat access); afterwards the server
 * exchanges the agent token + identity for a 15-minute token for that user
 * (POST /api/v1/oauth/staff-token), so every tool runs with the staff member's
 * own role, store and permissions, capped at the access level they chose.
 * An unlinked chat can only use the tools in this file.
 */

export const CHAT_IDENTITY_HEADER = "x-chat-identity";
export const STAFF_CHAT_TOOLS = ["link_my_chat", "unlink_my_chat", "my_chat_access"];

export const NOT_LINKED_MESSAGE =
  "STAFF_NOT_LINKED: this chat isn't linked to a TruERP account yet. Ask the user to open TruERP → Profile → Chat access, " +
  "create a link code and send it here (e.g. \"link ABCD-EFGH\"); then call link_my_chat with that code.";
export const NO_IDENTITY_MESSAGE =
  "STAFF_NOT_IDENTIFIED: this channel didn't provide a verified identity, so TruERP can't be used from here. " +
  "Use WhatsApp or Telegram, or the TruERP app.";

export interface StaffSession {
  token: string;
  until: number;
  storeId?: string;
  user: { id: string; name: string; role: string };
  access: string;
}

const cache = new Map<string, StaffSession | null>();
const cacheUntil = new Map<string, number>();
const key = (agentToken: string, identity: string) =>
  crypto.createHash("sha256").update(`${agentToken}|${identity}`).digest("hex");

function identityBody(identity: string): Record<string, string> | undefined {
  const body: Record<string, string> = {};
  for (const id of parseIdentity(identity)) {
    if (id.kind === "telegram" && !body.telegram_user_id) body.telegram_user_id = id.value;
    if (id.kind === "phone" && !body.phone) body.phone = id.value;
  }
  return Object.keys(body).length ? body : undefined;
}

async function postJson(baseUrl: string, path: string, agentToken: string, body: unknown) {
  const r = await fetch(`${baseUrl}${path}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${agentToken}`, "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  });
  return { status: r.status, body: (await r.json().catch(() => ({}))) as Record<string, any> };
}

export function forgetStaff(agentToken: string, identity: string) {
  const k = key(agentToken, identity);
  cache.delete(k);
  cacheUntil.delete(k);
}

/**
 * The staff member linked to this chat, or null when the chat isn't linked
 * (or has no verified identity). Throws when the backend can't be reached or
 * refuses the agent itself.
 */
export async function resolveStaff(baseUrl: string, agentToken: string, identity: string): Promise<StaffSession | null> {
  const body = identityBody(identity);
  if (!body) return null;
  const k = key(agentToken, identity);
  if ((cacheUntil.get(k) ?? 0) > Date.now()) return cache.get(k) ?? null;
  const r = await postJson(baseUrl, "/api/v1/oauth/staff-token", agentToken, body);
  let s: StaffSession | null = null;
  if (r.status === 200 && r.body.access_token) {
    s = {
      token: String(r.body.access_token),
      until: Date.now() + Math.max(60, Number(r.body.expires_in ?? 900) - 60) * 1000,
      storeId: r.body.store_id ? String(r.body.store_id) : undefined,
      user: r.body.user,
      access: String(r.body.access ?? ""),
    };
  } else if (r.status !== 404 && r.status !== 403) {
    throw new Error(`TruERP refused the staff chat agent (${r.status}): ${r.body.error_description ?? r.body.error ?? "unknown error"}`);
  }
  // Negative answers are re-checked after 10 s, so a fresh link works quickly.
  cache.set(k, s);
  cacheUntil.set(k, s ? s.until : Date.now() + 10_000);
  if (cache.size > 10_000) {
    for (const [kk, until] of cacheUntil) if (until < Date.now()) (cache.delete(kk), cacheUntil.delete(kk));
  }
  return s;
}

export function registerStaffChatTools(server: McpServer, ctx: Ctx) {
  const needChat = () => {
    if (!ctx.chat) throw new Error("This tool only works on a staff chat connection (an OAuth client with the staff_chat scope).");
    if (!identityBody(ctx.chat.identity)) throw new Error(NO_IDENTITY_MESSAGE);
    return ctx.chat;
  };

  server.registerTool(
    "link_my_chat",
    {
      title: "Link this chat to my TruERP account",
      description:
        "Link this WhatsApp/Telegram chat to the user's TruERP account with the one-time code they created in TruERP " +
        "(Profile → Chat access). Use it when the user sends a code such as \"link ABCD-EFGH\" or when another tool says STAFF_NOT_LINKED. " +
        "Codes are 8 letters/digits and expire after 10 minutes. Never invent a code.",
      inputSchema: { code: z.string().min(6).max(20).describe("The link code exactly as the user sent it, e.g. ABCD-EFGH") },
      annotations: { title: "Link this chat", readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
    },
    async ({ code }) => {
      try {
        const chat = needChat();
        const r = await postJson(ctx.api.baseUrl, "/api/v1/oauth/staff-link", chat.agentToken, { ...identityBody(chat.identity), code });
        if (r.status !== 200) throw new Error(r.body.error_description ?? r.body.error ?? `link failed (${r.status})`);
        chat.reset();
        const access = { read: "view only", write: "view and make changes", admin: "full admin" }[String(r.body.access)] ?? r.body.access;
        return asResult({
          linked: true,
          user: r.body.user,
          access: r.body.access,
          message: `This chat is now linked to ${r.body.user?.name} (${r.body.user?.role}) with ${access} access. All TruERP tools now act as that user.`,
        });
      } catch (err) {
        return asError(err);
      }
    },
  );

  server.registerTool(
    "unlink_my_chat",
    {
      title: "Unlink this chat",
      description: "Disconnect this chat from the user's TruERP account (when they ask to unlink, log out or stop access from this chat).",
      inputSchema: {},
      annotations: { title: "Unlink this chat", readOnlyHint: false, destructiveHint: true, idempotentHint: true, openWorldHint: false },
    },
    async () => {
      try {
        const chat = needChat();
        const r = await postJson(ctx.api.baseUrl, "/api/v1/oauth/staff-unlink", chat.agentToken, identityBody(chat.identity));
        if (r.status !== 200) throw new Error(r.body.error_description ?? r.body.error ?? `unlink failed (${r.status})`);
        chat.reset();
        return asResult({ unlinked: Boolean(r.body.unlinked), message: r.body.unlinked ? "This chat is no longer linked to TruERP." : "This chat wasn't linked." });
      } catch (err) {
        return asError(err);
      }
    },
  );

  server.registerTool(
    "my_chat_access",
    {
      title: "Who am I in TruERP",
      description: "Show which TruERP user this chat is linked to, their role and what the chat may do (view only, make changes, admin). Use it when the user asks who they are logged in as or what they can do.",
      inputSchema: {},
      annotations: { title: "Who am I", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false },
    },
    async () => {
      try {
        const chat = needChat();
        const s = await resolveStaff(ctx.api.baseUrl, chat.agentToken, chat.identity);
        if (!s) return asResult({ linked: false, message: NOT_LINKED_MESSAGE });
        return asResult({ linked: true, user: s.user, access: s.access, store_id: s.storeId });
      } catch (err) {
        return asError(err);
      }
    },
  );
}
