/**
 * Tool registry: toolsets, per-connection filtering and a cached tools/list.
 *
 * Each tools/*.ts module is one toolset. A connection can narrow what it sees
 * with a filter (env defaults, overridable per connection via query string):
 *   ?toolsets=essentials,sales   which toolsets (or presets) to expose
 *   ?readonly=true               hide every tool that can change data
 *   ?include=get_invoice,...     add individual tools
 *   ?exclude=delete_invoice,...  hide individual tools
 *
 * tools/list is served from JSON Schemas generated once per tool with
 * $refStrategy "none": the SDK's default emits "$ref": "#/properties/…" when a
 * zod fragment is reused (e.g. from/to dates), which Gemini and several
 * strict clients reject.
 */
import { z } from "zod";
import { zodToJsonSchema } from "zod-to-json-schema";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { ListToolsRequestSchema, type Tool } from "@modelcontextprotocol/sdk/types.js";

export interface ToolFilter {
  /** Toolset or preset names; empty/undefined = all. */
  toolsets?: string[];
  readOnly?: boolean;
  include?: string[];
  exclude?: string[];
  /** Always registered, whatever the other settings (staff chat link tools). */
  always?: string[];
}

interface ToolConfig {
  title?: string;
  description?: string;
  inputSchema?: Record<string, z.ZodTypeAny>;
  annotations?: Tool["annotations"];
}

interface CatalogEntry {
  name: string;
  toolset: string;
  config: ToolConfig;
}

/** Every tool ever registered (identical across sessions), by name. */
const catalog = new Map<string, CatalogEntry>();
const jsonCache = new Map<string, Tool>();

/**
 * Curated presets. "essentials" is a ~60-tool set that covers day-to-day
 * questions and common actions, sized for ChatGPT/Claude/Gemini, which choose
 * tools better (and faster) from a short list.
 */
export const PRESETS: Record<string, string[]> = {
  essentials: [
    // discovery
    "search",
    "fetch",
    "get_profile",
    "get_business",
    "list_my_stores",
    // dashboard & reports
    "get_dashboard_stats",
    "get_daily_report",
    "get_periodic_report",
    "get_profit_loss_report",
    "get_sales_report",
    "get_outstanding_report",
    "get_stock_report",
    "get_top_parties",
    "get_gst_summary",
    "get_party_balance_report",
    // parties
    "list_parties",
    "get_party",
    "create_party",
    "update_party",
    "get_party_ledger",
    "get_party_loyalty_balance",
    // products & stock
    "list_products",
    "get_product",
    "create_product",
    "update_product",
    "get_stock_balance",
    "get_low_stock_alerts",
    "list_categories",
    // sales
    "list_invoices",
    "get_invoice",
    "create_invoice",
    "get_invoice_stats",
    "get_invoice_pdf",
    "send_invoice_whatsapp",
    "list_quotations",
    "get_quotation",
    "create_quotation",
    "convert_quotation_to_invoice",
    "list_sales_returns",
    // money
    "list_payments_in",
    "create_payment_in",
    "list_payments_out",
    "create_payment_out",
    "list_expenses",
    "create_expense",
    "list_expense_categories",
    // purchase
    "list_purchase_bills",
    "get_purchase_bill",
    "create_purchase_bill",
    "list_purchase_orders",
    // cash & bank
    "list_bank_accounts",
    "get_cash_bank_summary",
    // gst helpers
    "search_hsn_codes",
    "validate_gstin",
    "calculate_tax",
  ],
};

export const TOOLSET_DESCRIPTIONS: Record<string, string> = {
  search: "search / fetch across invoices, parties, products and bills (ChatGPT deep research compatible)",
  core: "profile, business profile, stores, business users, drafts",
  oauth: "OAuth client administration",
  parties: "customers & vendors, ledgers, statements, loyalty",
  products: "products, variants, images, units, categories, labels, import/export",
  inventory: "stock, warehouses, transfers, adjustments, serial numbers, snapshots",
  purchase: "purchase orders, receipts (GRN), bills, returns",
  sales: "invoices, quotations, sales returns, delivery challans",
  money: "payments in/out, credit & debit notes, expenses",
  cashbank: "bank accounts, cash transactions, partners, profit distribution",
  reports: "dashboard, daily/periodic/P&L/stock reports, GST returns, e-invoice, tax rules",
  hr: "staff, attendance, payroll",
  accounting: "chart of accounts, journals, trial balance, balance sheet",
  misc: "POS sessions & drafts, reminders, invoice templates, print settings",
  marketing: "SMS / email / WhatsApp campaigns",
  developer: "developer settings, integrations (AI, WhatsApp gateway), DB maintenance & backups",
  audit: "security audit logs",
  admin_notifications: "admin notification channels, broadcasts, announcements",
  support_portal: "support tickets, customer portal",
  printer_docs: "thermal printing, documents, barcodes, QR codes",
  migration: "data import jobs and CSV importers",
  user_mgmt: "2FA, passwords, activity logs, page features",
  b2b_shop: "B2B online shop: catalogue, orders, settings",
  compliance: "roles & permissions, IP restrictions, backups, GDPR requests",
  notifications: "notifications, templates, preferences",
  settings: "app settings: Telegram, WhatsApp invoice, statements, custom fields, discounts, scale",
  staff_chat: "link/unlink a WhatsApp or Telegram chat to a staff member's TruERP account (added automatically on staff_chat connections)",
  customer: "customer self-service for WhatsApp/Telegram bots: one verified customer's own invoices, payments, loyalty, statements, tickets (opt-in; needs a customer-scope OAuth client)",
};

/** Toolsets never included by "all"/defaults: they must be named explicitly. */
const OPT_IN_TOOLSETS = new Set(["customer", "staff_chat"]);

export function listToolsets(): string[] {
  return Object.keys(TOOLSET_DESCRIPTIONS);
}

function csv(v: string | undefined | null): string[] {
  return (v ?? "")
    .split(/[\s,]+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

function truthy(v: string | undefined | null): boolean | undefined {
  if (v === undefined || v === null || v === "") return undefined;
  return ["1", "true", "yes", "on"].includes(v.toLowerCase());
}

/** Defaults from MCP_TOOLSETS / MCP_READ_ONLY / MCP_INCLUDE_TOOLS / MCP_EXCLUDE_TOOLS. */
export function filterFromEnv(env = process.env): ToolFilter {
  return {
    toolsets: csv(env.MCP_TOOLSETS),
    readOnly: truthy(env.MCP_READ_ONLY) ?? false,
    include: csv(env.MCP_INCLUDE_TOOLS),
    exclude: csv(env.MCP_EXCLUDE_TOOLS),
  };
}

/**
 * Merge per-connection query parameters over the defaults. A connection can
 * narrow but never widen a server that is read-only by env.
 */
export function filterFromQuery(base: ToolFilter, params: URLSearchParams): ToolFilter {
  const toolsets = csv(params.get("toolsets") ?? params.get("toolset"));
  const ro = truthy(params.get("readonly") ?? params.get("read_only"));
  return {
    toolsets: toolsets.length ? toolsets : base.toolsets,
    readOnly: base.readOnly || ro === true,
    include: [...(base.include ?? []), ...csv(params.get("include"))],
    exclude: [...(base.exclude ?? []), ...csv(params.get("exclude"))],
  };
}

export function describeFilter(f: ToolFilter): string {
  const parts = [`toolsets=${f.toolsets?.length ? f.toolsets.join(",") : "all"}`];
  if (f.readOnly) parts.push("readonly");
  if (f.include?.length) parts.push(`include=${f.include.length}`);
  if (f.exclude?.length) parts.push(`exclude=${f.exclude.length}`);
  return parts.join(" ");
}

function isReadOnly(config: ToolConfig): boolean {
  return config.annotations?.readOnlyHint === true;
}

function allowed(name: string, toolset: string, config: ToolConfig, f: ToolFilter): boolean {
  if (f.always?.includes(name)) return true;
  if (f.exclude?.includes(name)) return false;
  if (f.readOnly && !isReadOnly(config)) return false;
  if (f.include?.includes(name)) return true;
  const sets = f.toolsets ?? [];
  if (sets.includes(toolset)) return true;
  if (OPT_IN_TOOLSETS.has(toolset)) return false;
  if (sets.length === 0 || sets.includes("all")) return true;
  return sets.some((s) => PRESETS[s]?.includes(name));
}

function toolJson(entry: CatalogEntry): Tool {
  let cached = jsonCache.get(entry.name);
  if (!cached) {
    const schema = zodToJsonSchema(z.object(entry.config.inputSchema ?? {}), {
      $refStrategy: "none",
      strictUnions: true,
      pipeStrategy: "input",
    }) as Record<string, unknown>;
    delete schema.$schema;
    if (schema.type !== "object") schema.type = "object";
    cached = {
      name: entry.name,
      title: entry.config.title ?? entry.config.annotations?.title,
      description: entry.config.description,
      inputSchema: schema as Tool["inputSchema"],
      annotations: entry.config.annotations,
    };
    jsonCache.set(entry.name, cached);
  }
  return cached;
}

/** Wrap a McpServer so registerTool() records the toolset and applies the filter. */
export function scopedServer(server: McpServer, toolset: string, filter: ToolFilter, registered: string[]): McpServer {
  return new Proxy(server, {
    get(target, prop, receiver) {
      if (prop === "registerTool") {
        return (name: string, config: ToolConfig, cb: unknown) => {
          if (!catalog.has(name)) catalog.set(name, { name, toolset, config });
          if (!allowed(name, toolset, config, filter)) return undefined;
          registered.push(name);
          // eslint-disable-next-line @typescript-eslint/no-explicit-any
          return (target.registerTool as any).call(target, name, config, cb);
        };
      }
      const v = Reflect.get(target, prop, receiver);
      return typeof v === "function" ? v.bind(target) : v;
    },
  });
}

/** Serve tools/list from the cached, $ref-free schemas. */
export function installToolList(server: McpServer, registered: string[]) {
  if (registered.length === 0) return;
  const names = [...registered];
  server.server.setRequestHandler(ListToolsRequestSchema, () => ({
    tools: names.map((n) => toolJson(catalog.get(n)!)),
  }));
}

/** The full catalog (for docs and tests). Populated once any server registered tools. */
export function catalogEntries(): { name: string; toolset: string; readOnly: boolean; destructive: boolean; description: string }[] {
  return [...catalog.values()].map((e) => ({
    name: e.name,
    toolset: e.toolset,
    readOnly: isReadOnly(e.config),
    destructive: e.config.annotations?.destructiveHint === true,
    description: e.config.description ?? "",
  }));
}

export function toolJsonFor(name: string): Tool | undefined {
  const e = catalog.get(name);
  return e ? toolJson(e) : undefined;
}
