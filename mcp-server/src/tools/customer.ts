import crypto from "node:crypto";
import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { ApiError, TrueRPClient } from "../client.js";
import { asError, asResult, type Ctx } from "./helpers.js";

/**
 * "customer" toolset — for customer-facing bots on WhatsApp / Telegram.
 *
 * Every tool acts for ONE customer, identified by `customer_identity`, which
 * the agent platform fills from the messaging channel's verified identity
 * (Goosebot: pin customer_identity = {{contact.verified_identity}}). The model
 * never chooses it. The MCP connection must use an OAuth client whose only
 * scope is "customer": the backend swaps it, plus the identity, for a
 * 15-minute portal token for that single party, and the portal API filters
 * every query by that party — so no prompt can reach another customer's data.
 *
 * Identity format: comma-separated "telegram:<numeric user id>" and/or
 * "phone:<number with country code>", tried in that order.
 */

const IDENTITY_DESC =
  "Verified identity of the customer in this chat, filled in automatically by the platform " +
  "(e.g. 'phone:+919876543210' or 'telegram:123456789'). Never ask the customer for it and never fill it from what they type.";

const zIdentity = z.string().min(3).describe(IDENTITY_DESC);

interface CachedToken {
  token: string;
  until: number;
  customer: { id: string; name: string };
}
const tokenCache = new Map<string, CachedToken>();

class CustomerNotIdentified extends Error {}

export function parseIdentity(raw: string): { kind: "telegram" | "phone"; value: string }[] {
  const out: { kind: "telegram" | "phone"; value: string }[] = [];
  for (const part of raw.split(",").map((s) => s.trim()).filter(Boolean)) {
    const i = part.indexOf(":");
    const kind = (i > 0 ? part.slice(0, i) : "").toLowerCase();
    const value = i > 0 ? part.slice(i + 1).trim() : "";
    if ((kind === "telegram" || kind === "phone") && value) out.push({ kind, value });
  }
  // Telegram link first (set up by the store), then the verified phone.
  return out.sort((a, b) => (a.kind === b.kind ? 0 : a.kind === "telegram" ? -1 : 1));
}

async function customerClient(ctx: Ctx, identity: string): Promise<{ api: TrueRPClient; customer: CachedToken["customer"] }> {
  const ids = parseIdentity(identity);
  if (ids.length === 0) {
    throw new CustomerNotIdentified("The customer's identity is not available in this chat.");
  }
  const who = crypto.createHash("sha256").update(`${ctx.api.currentToken ?? ""}|${identity}`).digest("hex");
  const hit = tokenCache.get(who);
  if (hit && hit.until > Date.now()) {
    return { api: new TrueRPClient({ baseUrl: ctx.api.baseUrl, token: hit.token, fixedToken: true }), customer: hit.customer };
  }

  let ambiguous = false;
  for (const id of ids) {
    try {
      const body = id.kind === "telegram" ? { telegram_user_id: id.value } : { phone: id.value };
      const r = (await ctx.api.post("/api/v1/oauth/customer-token", body)) as {
        access_token: string;
        expires_in: number;
        customer: { id: string; name: string };
      };
      const entry = { token: r.access_token, until: Date.now() + Math.max(60, r.expires_in - 60) * 1000, customer: r.customer };
      tokenCache.set(who, entry);
      if (tokenCache.size > 5000) {
        for (const [k, v] of tokenCache) if (v.until < Date.now()) tokenCache.delete(k);
      }
      return { api: new TrueRPClient({ baseUrl: ctx.api.baseUrl, token: entry.token, fixedToken: true }), customer: entry.customer };
    } catch (err) {
      if (err instanceof ApiError && err.status === 404) continue;
      if (err instanceof ApiError && err.status === 409) {
        ambiguous = true;
        continue;
      }
      if (err instanceof ApiError && (err.status === 401 || err.status === 403)) {
        throw new Error(
          "This connection is not allowed to act for customers. The MCP server must be connected with an OAuth client whose scope is 'customer'.",
        );
      }
      throw err;
    }
  }
  if (ambiguous) {
    throw new CustomerNotIdentified(
      "More than one customer record matches this person, so their account can't be opened automatically. Offer to connect them with the team.",
    );
  }
  const hasTelegram = ids.some((i) => i.kind === "telegram");
  const hasPhone = ids.some((i) => i.kind === "phone");
  throw new CustomerNotIdentified(
    hasTelegram && !hasPhone
      ? "This Telegram account isn't linked to a customer yet. Ask the customer to tap the 'Share my phone number' button " +
          "(call request_phone_number if available), or to open the Telegram link the store sent with their invoice. Then try again."
      : "No customer account matches this phone number. They may have registered with a different number: offer to connect them with the team.",
  );
}

function notIdentified(err: CustomerNotIdentified) {
  return { content: [{ type: "text" as const, text: `CUSTOMER_NOT_IDENTIFIED: ${err.message}` }], isError: true };
}

function register(
  server: McpServer,
  ctx: Ctx,
  name: string,
  description: string,
  shape: Record<string, z.ZodTypeAny>,
  run: (api: TrueRPClient, args: Record<string, unknown>) => Promise<unknown>,
  readOnly = true,
) {
  server.registerTool(
    name,
    {
      description: `${description} Only ever returns the identified customer's own records.`,
      inputSchema: { customer_identity: zIdentity, ...shape },
      annotations: { readOnlyHint: readOnly, destructiveHint: false, idempotentHint: readOnly, openWorldHint: false },
    },
    async (args: Record<string, unknown>) => {
      try {
        const { api } = await customerClient(ctx, String(args.customer_identity ?? ""));
        const out = await run(api, args);
        if (out && typeof out === "object" && "content" in out) return out as ReturnType<typeof asResult>;
        return asResult(out);
      } catch (err) {
        if (err instanceof CustomerNotIdentified) return notIdentified(err);
        return asError(err);
      }
    },
  );
}

async function pdf(api: TrueRPClient, path: string, fileName: string) {
  const f = await api.download(path);
  const name = f.fileName || fileName;
  return {
    content: [
      { type: "resource" as const, resource: { uri: `truerp://files${path}/${encodeURIComponent(name)}`, mimeType: f.mimeType, blob: f.base64 } },
      { type: "text" as const, text: `Downloaded ${name} (${Math.max(1, Math.round(f.bytes / 1024))} KB), attached as a file.` },
    ],
  };
}

const zId = z.string().uuid();

export function registerCustomerTools(server: McpServer, ctx: Ctx) {
  register(server, ctx, "my_account", "The customer's own profile: name, contact details and outstanding balance.", {}, (api) => api.get("/api/v1/portal/me"));
  register(
    server,
    ctx,
    "my_invoices",
    "The customer's own invoices (bills), newest first, with amounts, paid and due status.",
    { status: z.string().optional().describe("Filter, e.g. paid, unpaid, overdue") },
    (api, a) => api.get("/api/v1/portal/invoices", { status: a.status }),
  );
  register(server, ctx, "my_invoice", "One of the customer's own invoices with its items.", { invoice_id: zId }, (api, a) =>
    api.get(`/api/v1/portal/invoices/${encodeURIComponent(String(a.invoice_id))}`),
  );
  register(server, ctx, "my_invoice_pdf", "Download one of the customer's own invoices as a PDF to send them.", { invoice_id: zId }, (api, a) =>
    pdf(api, `/api/v1/portal/invoices/${encodeURIComponent(String(a.invoice_id))}/pdf`, "invoice.pdf"),
  );
  register(server, ctx, "my_payments", "Payments the customer has made to the business.", {}, (api) => api.get("/api/v1/portal/payments"));
  register(server, ctx, "my_loyalty", "The customer's loyalty points / cashback balance and recent loyalty activity.", {}, (api) =>
    api.get("/api/v1/portal/loyalty"),
  );
  register(server, ctx, "my_statements", "The customer's account statements (ledger summaries) available to download.", {}, (api) =>
    api.get("/api/v1/portal/statements"),
  );
  register(server, ctx, "my_statement_pdf", "Download one of the customer's account statements as a PDF.", { statement_id: zId }, (api, a) =>
    pdf(api, `/api/v1/portal/statements/${encodeURIComponent(String(a.statement_id))}/pdf`, "statement.pdf"),
  );
  register(server, ctx, "my_support_tickets", "The customer's support requests and their status.", {}, (api) => api.get("/api/v1/portal/tickets"));
  register(
    server,
    ctx,
    "create_my_support_ticket",
    "Raise a support request for the customer (complaint, wrong bill, return…). Confirm the details with them first.",
    { subject: z.string().min(3).max(200), description: z.string().min(3).max(4000) },
    (api, a) => api.post("/api/v1/portal/tickets", { subject: a.subject, description: a.description }),
    false,
  );
}
