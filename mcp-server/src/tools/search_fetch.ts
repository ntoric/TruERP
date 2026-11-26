import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { asError, type Ctx } from "./helpers.js";

/**
 * search / fetch — the two-tool contract ChatGPT uses for deep research and
 * company-knowledge connectors (and a handy entry point for any client):
 *   search({query}) → {"results":[{id,title,url,text}]}
 *   fetch({id})     → {id,title,text,url,metadata}
 * IDs look like "invoice:<uuid>", "party:<uuid>", "product:<uuid>", "bill:<uuid>".
 */

const APP_URL = (process.env.TRUERP_APP_URL || "").replace(/\/+$/, "");

type Rec = Record<string, unknown>;

const KINDS = {
  invoice: { list: "/api/v1/invoices", key: "invoices", get: "/api/v1/invoices/", url: (id: string) => `/invoices/view?id=${id}` },
  party: { list: "/api/v1/parties", key: "parties", get: "/api/v1/parties/", url: (id: string) => `/parties/ledger?party_id=${id}` },
  product: { list: "/api/v1/products", key: "products", get: "/api/v1/products/", url: (id: string) => `/products/edit/${id}` },
  bill: { list: "/api/v1/purchase/bills", key: "bills", get: "/api/v1/purchase/bills/", url: (id: string) => `/purchase-invoices/view?id=${id}` },
} as const;
type Kind = keyof typeof KINDS;

function rows(data: unknown, key: string): Rec[] {
  if (Array.isArray(data)) return data as Rec[];
  if (data && typeof data === "object") {
    const d = data as Rec;
    for (const k of [key, "data", "items", "results"]) {
      if (Array.isArray(d[k])) return d[k] as Rec[];
    }
  }
  return [];
}

function str(v: unknown): string {
  return v === undefined || v === null ? "" : String(v);
}

function inr(v: unknown): string {
  const n = Number(v);
  if (!Number.isFinite(n)) return "";
  return "₹" + n.toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

function day(v: unknown): string {
  const s = str(v);
  return s ? s.slice(0, 10) : "";
}

function partyName(r: Rec): string {
  const p = r.party as Rec | undefined;
  return str(p?.name ?? r.party_name ?? (r.vendor as Rec | undefined)?.name ?? r.customer_name);
}

function title(kind: Kind, r: Rec): string {
  switch (kind) {
    case "invoice":
      return [`Invoice ${str(r.invoice_number)}`, partyName(r), inr(r.total_amount), str(r.status), day(r.date)].filter(Boolean).join(" · ");
    case "bill":
      return [`Purchase bill ${str(r.bill_number)}`, partyName(r), inr(r.total_amount), str(r.status), day(r.bill_date)].filter(Boolean).join(" · ");
    case "party":
      return [str(r.name), str(r.party_type), r.balance !== undefined ? `balance ${inr(r.balance)}` : "", str(r.phone)].filter(Boolean).join(" · ");
    case "product":
      return [str(r.name), str(r.item_code || r.sku), r.sale_price !== undefined ? `price ${inr(r.sale_price)}` : "", r.stock !== undefined ? `stock ${str(r.stock)}` : ""]
        .filter(Boolean)
        .join(" · ");
  }
}

function link(kind: Kind, id: string): string {
  return APP_URL ? APP_URL + KINDS[kind].url(id) : `truerp://${kind}/${id}`;
}

function json(data: unknown) {
  return { content: [{ type: "text" as const, text: JSON.stringify(data) }] };
}

export function registerSearchTools(server: McpServer, ctx: Ctx) {
  server.registerTool(
    "search",
    {
      title: "Search TruERP",
      description:
        "Search the business's invoices, purchase bills, customers/vendors (parties) and products by name, number, phone or GSTIN. " +
        'Returns {"results":[{id,title,url,text}]}; pass an id to fetch for the full record.',
      inputSchema: {
        query: z.string().min(1).describe("What to look for, e.g. 'Ramesh Traders', 'INV-0042', '9876543210', 'basmati rice'"),
        types: z
          .array(z.enum(["invoice", "bill", "party", "product"]))
          .optional()
          .describe("Limit to these record types (default: all)"),
        limit: z.number().int().min(1).max(25).optional().describe("Results per type (default 5)"),
      },
      annotations: { title: "Search TruERP", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false },
    },
    async (args) => {
      try {
        const query = String(args.query).trim();
        const kinds = (args.types?.length ? args.types : (Object.keys(KINDS) as Kind[])) as Kind[];
        const limit = args.limit ?? 5;
        const settled = await Promise.allSettled(
          kinds.map(async (kind) => {
            const data = await ctx.api.get(KINDS[kind].list, { search: query, page: 1, per_page: limit });
            return rows(data, KINDS[kind].key)
              .slice(0, limit)
              .filter((r) => r.id)
              .map((r) => {
                const id = str(r.id);
                const t = title(kind, r);
                return { id: `${kind}:${id}`, title: t, url: link(kind, id), text: t };
              });
          }),
        );
        const results = settled.flatMap((s) => (s.status === "fulfilled" ? s.value : []));
        const errors = settled
          .map((s, i) => (s.status === "rejected" ? `${kinds[i]}: ${s.reason instanceof Error ? s.reason.message : String(s.reason)}` : ""))
          .filter(Boolean);
        if (results.length === 0 && errors.length === kinds.length) {
          return asError(new Error(errors.join("; ")));
        }
        return json(errors.length ? { results, partial_errors: errors } : { results });
      } catch (err) {
        return asError(err);
      }
    },
  );

  server.registerTool(
    "fetch",
    {
      title: "Fetch TruERP record",
      description:
        "Fetch the full record for an id returned by search (e.g. 'invoice:<uuid>', 'party:<uuid>', 'product:<uuid>', 'bill:<uuid>'). " +
        "Returns {id,title,text,url,metadata} where text is the record as JSON.",
      inputSchema: {
        id: z.string().min(3).describe("Id from search, e.g. 'invoice:6f1c…'"),
      },
      annotations: { title: "Fetch TruERP record", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false },
    },
    async (args) => {
      try {
        const raw = String(args.id).trim();
        const sep = raw.indexOf(":");
        const kind = (sep > 0 ? raw.slice(0, sep) : "") as Kind;
        const id = sep > 0 ? raw.slice(sep + 1) : raw;
        if (!(kind in KINDS)) {
          throw new Error("id must look like 'invoice:<uuid>', 'bill:<uuid>', 'party:<uuid>' or 'product:<uuid>' (as returned by search)");
        }
        const record = (await ctx.api.get(KINDS[kind].get + encodeURIComponent(id))) as Rec;
        const body = (record && typeof record === "object" && !Array.isArray(record) && (record[kind] as Rec)) || record;
        let text = JSON.stringify(body, null, 2);
        if (text.length > 50000) text = text.slice(0, 50000) + "\n…[truncated]";
        return json({
          id: raw,
          title: title(kind, body as Rec) || raw,
          text,
          url: link(kind, id),
          metadata: { type: kind, record_id: id },
        });
      } catch (err) {
        return asError(err);
      }
    },
  );
}
