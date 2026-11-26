import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, downloadEndpoint, zUuid, zDate, zPage, zPerPage, zSearch, fileUploadEndpoint, mergeUpdateEndpoint, custom, zFromToDate, type Ctx } from "./helpers.js";

const partyFields = {
  name: z.string().describe("Party display name"),
  phone: z.string().optional(),
  email: z.string().optional(),
  gstin: z.string().optional().describe("15-char GSTIN"),
  address: z.string().optional(),
  city: z.string().optional(),
  state: z.string().optional(),
  pincode: z.string().optional(),
  state_code: z.string().optional().describe("2-digit GST state code"),
  category: z.string().optional().describe("Free-form grouping/category label"),
  party_type: z.string().describe("customer | vendor | both"),
  opening_balance: z.number().optional().describe("Positive = party owes you (receivable); negative = you owe party"),
  balance: z.number().optional(),
  credit_limit: z.number().optional(),
  tan: z.string().optional(),
  pan: z.string().optional(),
  notes: z.string().optional(),
  is_active: z.boolean().optional(),
};

export function registerPartyTools(server: McpServer, ctx: Ctx) {
  endpoint(
    server,
    ctx,
    "list_parties",
    "List parties (customers/vendors) with search, category/type filters and optional pagination.",
    "GET",
    "/api/v1/parties",
    {
      search: zSearch,
      category: z.string().optional(),
      party_type: z.string().optional().describe("customer | vendor"),
      page: zPage,
      per_page: zPerPage,
    },
  );
  endpoint(server, ctx, "get_party", "Get a party by ID.", "GET", "/api/v1/parties/:id", { id: zUuid });
  endpoint(server, ctx, "get_party_stats", "Get aggregate party stats (total parties, to-collect, to-pay).", "GET", "/api/v1/parties/stats");
  endpoint(server, ctx, "create_party", "Create a customer or vendor.", "POST", "/api/v1/parties", partyFields);
  endpoint(
    server,
    ctx,
    "update_party",
    "Update a party.",
    "PUT",
    "/api/v1/parties/:id",
    { id: zUuid, ...Object.fromEntries(Object.entries(partyFields).map(([k, v]) => [k, (v as z.ZodTypeAny).optional()])) },
  );
  endpoint(server, ctx, "delete_party", "Delete a party (soft delete).", "DELETE", "/api/v1/parties/:id", { id: zUuid }, { destructive: true });

  endpoint(
    server,
    ctx,
    "get_party_ledger",
    "Get the full ledger for a party: opening balance, every transaction (invoices, payments, returns, notes) and running balance.",
    "GET",
    "/api/v1/parties/:id/ledger",
    { id: zUuid, from: zDate.optional(), to: zDate.optional() },
  );
  downloadEndpoint(
    server,
    ctx,
    "get_party_ledger_pdf",
    "Download a party ledger as PDF (base64 blob).",
    "/api/v1/parties/:id/ledger/pdf",
    { id: zUuid, from: zDate.optional(), to: zDate.optional() },
    "party-ledger.pdf",
  );
  endpoint(
    server,
    ctx,
    "get_party_aging",
    "Get receivable/payable aging buckets for a party.",
    "GET",
    "/api/v1/customer-statements/parties/:id/aging",
    { id: zUuid },
  );
  endpoint(
    server,
    ctx,
    "get_aging_report",
    "Get aging report across all parties (outstanding bucketed by age).",
    "GET",
    "/api/v1/customer-statements/aging-report",
  );

  endpoint(
    server,
    ctx,
    "bulk_delete_parties",
    "Delete many parties at once. Pass ids, or all_matching+filters to delete by filter.",
    "POST",
    "/api/v1/parties/bulk/delete",
    {
      ids: z.array(zUuid).optional(),
      all_matching: z.boolean().optional(),
      filters: z
        .object({ search: z.string().optional(), category: z.string().optional(), party_type: z.string().optional() })
        .optional(),
    },
    { destructive: true },
  );
  endpoint(
    server,
    ctx,
    "bulk_update_party_category",
    "Assign a category label to many parties at once.",
    "POST",
    "/api/v1/parties/bulk/update-category",
    {
      ids: z.array(zUuid).optional(),
      category: z.string(),
      all_matching: z.boolean().optional(),
      filters: z
        .object({ search: z.string().optional(), category: z.string().optional(), party_type: z.string().optional() })
        .optional(),
    },
  );

  // ---- Loyalty ----
  endpoint(server, ctx, "get_loyalty_settings", "Get loyalty program settings.", "GET", "/api/v1/loyalty/settings");
  endpoint(
    server,
    ctx,
    "update_loyalty_settings",
    "Update loyalty program settings.",
    "PUT",
    "/api/v1/loyalty/settings",
    {
      is_enabled: z.boolean().optional(),
      spend_amount: z.number().optional().describe("Amount spent to earn points_per_spend points"),
      points_per_spend: z.number().int().optional(),
      point_value: z.number().optional().describe("Currency value per redeemed point"),
      min_redeem_points: z.number().int().optional(),
      max_redeem_percent: z.number().optional(),
      reward_type: z
        .enum(["points", "cash"])
        .optional()
        .describe("points = earn/redeem points; cash = credit cashback_percent of each bill as ₹ cashback"),
      cashback_percent: z.number().optional().describe("Cash mode: % of bill credited as ₹ cashback"),
      min_redeem_amount: z.number().optional().describe("Cash mode: minimum ₹ cashback per redemption"),
      earn_basis: z
        .enum(["bill", "margin", "category"])
        .optional()
        .describe("bill = earn rate applies to bill total; margin = applies to profit on items meeting min_margin_percent; category = rewards come from loyalty categories (configured in the app's Loyalty page)"),
      min_margin_percent: z
        .number()
        .optional()
        .describe("Margin basis: minimum item margin % on selling price for an item to earn rewards"),
    },
  );
  endpoint(server, ctx, "get_loyalty_stats", "Get loyalty program stats.", "GET", "/api/v1/loyalty/stats");
  endpoint(
    server,
    ctx,
    "list_loyalty_transactions",
    "List loyalty point transactions (earn/redeem/adjust/expire).",
    "GET",
    "/api/v1/loyalty/transactions",
    { party_id: zUuid.optional(), page: zPage, per_page: zPerPage },
  );
  endpoint(
    server,
    ctx,
    "list_loyalty_customers",
    "List customers with their loyalty point balances.",
    "GET",
    "/api/v1/loyalty/customers",
    { search: zSearch, page: zPage, per_page: zPerPage },
  );
  endpoint(
    server,
    ctx,
    "get_party_loyalty_balance",
    "Get a party's current loyalty point balance.",
    "GET",
    "/api/v1/loyalty/parties/:party_id",
    { party_id: zUuid },
  );
  endpoint(
    server,
    ctx,
    "adjust_party_loyalty",
    "Manually adjust a party's loyalty points or ₹ cashback balance (positive or negative).",
    "POST",
    "/api/v1/loyalty/parties/:party_id/adjust",
    {
      party_id: zUuid,
      points: z.number().int().optional().describe("Points delta (points mode)"),
      amount: z.number().optional().describe("₹ cashback delta (cash mode)"),
      notes: z.string().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "list_loyalty_excluded_customers",
    "List customers excluded from the loyalty program (they neither earn nor redeem).",
    "GET",
    "/api/v1/loyalty/excluded",
  );
  endpoint(
    server,
    ctx,
    "set_party_loyalty_exclusion",
    "Exclude a customer from the loyalty program (no earning or redemption; balance is kept) or include them again.",
    "PUT",
    "/api/v1/loyalty/parties/:party_id/exclusion",
    {
      party_id: zUuid,
      excluded: z.boolean().describe("true = exclude from loyalty, false = include again"),
      reason: z.string().optional().describe("Optional reason, recorded in the audit log"),
    },
  );
  endpoint(
    server,
    ctx,
    "calculate_loyalty_redemption",
    "Preview how many points can be redeemed against a bill amount.",
    "POST",
    "/api/v1/loyalty/calculate-redemption",
    { party_id: zUuid, bill_amount: z.number(), points: z.number().int().optional() },
    { paramStyle: "body" },
  );

  // ---- Customer statements ----
  endpoint(
    server,
    ctx,
    "generate_customer_statement",
    "Generate a customer account statement for a date range.",
    "POST",
    "/api/v1/customer-statements",
    {
      party_id: zUuid,
      from_date: zDate,
      to_date: zDate,
    },
  );
  endpoint(
    server,
    ctx,
    "list_customer_statements",
    "List generated customer statements.",
    "GET",
    "/api/v1/customer-statements",
    { party_id: zUuid.optional(), page: zPage, per_page: zPerPage },
  );
  endpoint(server, ctx, "get_customer_statement", "Get a customer statement by ID.", "GET", "/api/v1/customer-statements/:id", { id: zUuid });
  endpoint(server, ctx, "delete_customer_statement", "Delete a customer statement.", "DELETE", "/api/v1/customer-statements/:id", { id: zUuid }, { destructive: true });
  downloadEndpoint(
    server,
    ctx,
    "get_customer_statement_pdf",
    "Download a customer statement PDF (base64 blob).",
    "/api/v1/customer-statements/:id/pdf",
    { id: zUuid },
    "customer-statement.pdf",
  );

  // ---------- Exports & statements ----------
  downloadEndpoint(server, ctx, "export_party_ledger_excel", "Download a party's ledger as Excel.", "/api/v1/parties/:id/ledger/excel", { id: zUuid, ...zFromToDate }, "party-ledger.xlsx");
  downloadEndpoint(server, ctx, "get_party_statement_pdf", "Download a party's account statement as PDF.", "/api/v1/parties/:id/statement/pdf", { id: zUuid, ...zFromToDate }, "statement.pdf");
  downloadEndpoint(
    server,
    ctx,
    "export_parties_pdf",
    "Download the party list (with balances) as PDF.",
    "/api/v1/parties/pdf",
    { search: zSearch, category: z.string().optional(), party_type: z.string().optional(), balance: z.string().optional().describe("receivable | payable | zero") },
    "parties.pdf",
  );
  endpoint(
    server,
    ctx,
    "send_party_statement",
    "Send a party their account statement on WhatsApp or Telegram.",
    "POST",
    "/api/v1/parties/:id/statement/send",
    { id: zUuid, channel: z.enum(["whatsapp", "telegram"]).optional(), from_date: z.string().optional(), to_date: z.string().optional(), recipient: z.string().optional().describe("Override phone / chat id") },
  );
  const zBulkFilters = z
    .object({ search: z.string().optional(), category: z.string().optional(), party_type: z.string().optional(), balance: z.string().optional() })
    .optional()
    .describe("Used with all_matching=true");
  endpoint(
    server,
    ctx,
    "send_party_statements_bulk",
    "Send statements to many parties at once (selected ids, or all parties matching filters).",
    "POST",
    "/api/v1/parties/statement/send-bulk",
    {
      channel: z.enum(["whatsapp", "telegram"]).optional(),
      from_date: z.string().optional(),
      to_date: z.string().optional(),
      ids: z.array(zUuid).optional(),
      all_matching: z.boolean().optional(),
      filters: zBulkFilters,
      include_zero_balance: z.boolean().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "get_party_statement_logs",
    "Delivery log of sent party statements.",
    "GET",
    "/api/v1/parties/statement/logs",
    { party_id: zUuid.optional(), channel: z.string().optional(), limit: z.number().int().optional() },
  );
  endpoint(server, ctx, "list_party_statement_exclusions", "Parties excluded from bulk/scheduled statements.", "GET", "/api/v1/parties/statement/exclusions");
  endpoint(
    server,
    ctx,
    "add_party_statement_exclusions",
    "Exclude parties from bulk/scheduled statements.",
    "POST",
    "/api/v1/parties/statement/exclusions",
    { party_ids: z.array(zUuid).optional(), all_matching: z.boolean().optional(), filters: zBulkFilters },
  );
  endpoint(server, ctx, "remove_party_statement_exclusion", "Include a party in statements again.", "DELETE", "/api/v1/parties/statement/exclusions/:pid", { pid: zUuid.describe("Party id") });

  // ---------- Statement schedules ----------
  const zSchedule = {
    name: z.string().optional(),
    is_enabled: z.boolean().optional(),
    channel: z.enum(["whatsapp", "telegram"]).optional(),
    frequency: z.string().optional().describe("once | daily | weekly | monthly"),
    run_date: z.string().optional().describe("YYYY-MM-DD for frequency=once"),
    weekday: z.number().int().min(0).max(6).optional().describe("0=Sunday, for weekly"),
    day_of_month: z.number().int().min(1).max(31).optional().describe("For monthly"),
    send_time: z.string().optional().describe("HH:MM"),
    period: z.string().optional().describe("Statement period, e.g. this_month, last_month, last_n_days, custom"),
    period_days: z.number().int().optional(),
    from_date: z.string().optional(),
    to_date: z.string().optional(),
    party_ids: z.array(zUuid).optional(),
    filters: zBulkFilters,
    include_zero_balance: z.boolean().optional(),
  };
  endpoint(server, ctx, "list_party_statement_schedules", "List automatic statement schedules.", "GET", "/api/v1/parties/statement/schedules");
  endpoint(server, ctx, "create_party_statement_schedule", "Create an automatic statement schedule.", "POST", "/api/v1/parties/statement/schedules", zSchedule);
  endpoint(server, ctx, "update_party_statement_schedule", "Update a statement schedule (send the full schedule).", "PUT", "/api/v1/parties/statement/schedules/:sid", { sid: zUuid.describe("Schedule id"), ...zSchedule });
  endpoint(server, ctx, "set_party_statement_schedule_enabled", "Pause or resume a statement schedule.", "PUT", "/api/v1/parties/statement/schedules/:sid/enabled", { sid: zUuid, enabled: z.boolean() });
  endpoint(server, ctx, "run_party_statement_schedule_now", "Run a statement schedule immediately.", "POST", "/api/v1/parties/statement/schedules/:sid/run", { sid: zUuid });
  endpoint(server, ctx, "delete_party_statement_schedule", "Delete a statement schedule.", "DELETE", "/api/v1/parties/statement/schedules/:sid", { sid: zUuid });

  // ---------- Telegram link ----------
  endpoint(server, ctx, "get_party_telegram_link", "Get the Telegram link a party opens to receive invoices/statements, and whether they are linked.", "GET", "/api/v1/parties/:id/telegram", { id: zUuid });
  endpoint(server, ctx, "unlink_party_telegram", "Unlink a party's Telegram chat.", "DELETE", "/api/v1/parties/:id/telegram", { id: zUuid });

  // ---------- Import ----------
  fileUploadEndpoint(
    server,
    ctx,
    "import_parties_csv",
    "Import customers/vendors from a CSV file (pass the CSV text as csv_data).",
    "/api/v1/parties/import/csv",
    { default_party_type: z.enum(["customer", "vendor"]).optional(), vendor_hints: z.string().optional() },
  );

  // ---------- Loyalty cards ----------
  endpoint(server, ctx, "list_loyalty_cards", "List loyalty card batches / cards.", "GET", "/api/v1/loyalty/cards", { batch_id: z.string().optional(), search: zSearch });
  endpoint(server, ctx, "lookup_loyalty_card", "Find a loyalty card by its number (and the customer it is assigned to).", "GET", "/api/v1/loyalty/cards/lookup", { number: z.string() });
  endpoint(server, ctx, "get_next_available_loyalty_card", "Next unassigned loyalty card number.", "GET", "/api/v1/loyalty/cards/next-available");
  endpoint(server, ctx, "generate_loyalty_cards", "Generate a batch of loyalty card numbers.", "POST", "/api/v1/loyalty/cards/generate", { count: z.number().int().min(1).max(10000) });
  endpoint(server, ctx, "assign_next_loyalty_card", "Assign the next free loyalty card to a customer.", "POST", "/api/v1/loyalty/cards/assign-next", { party_id: zUuid });
  endpoint(server, ctx, "assign_loyalty_card", "Assign a specific loyalty card to a customer.", "POST", "/api/v1/loyalty/cards/:id/assign", { id: z.string().describe("Card id"), party_id: zUuid });
  endpoint(server, ctx, "delete_loyalty_card", "Delete a loyalty card.", "DELETE", "/api/v1/loyalty/cards/:id", { id: z.string() });
  endpoint(server, ctx, "get_loyalty_card_design", "Get the printable loyalty card design.", "GET", "/api/v1/loyalty/card-design");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_loyalty_card_design",
    "Update the printable loyalty card design (colours, texts, graphics).",
    "/api/v1/loyalty/card-design",
    "/api/v1/loyalty/card-design",
    {
      theme: z.string().optional(),
      primary_color: z.string().optional(),
      accent_color: z.string().optional(),
      card_prefix: z.string().optional(),
      card_title: z.string().optional(),
      tagline: z.string().optional(),
      footer_text: z.string().optional(),
      back_terms: z.string().optional(),
      show_logo: z.boolean().optional(),
      show_chip: z.boolean().optional(),
      include_back: z.boolean().optional(),
      font_family: z.string().optional(),
      number_font: z.string().optional(),
      decor: z.string().optional(),
      front_graphic: z.string().optional(),
      back_graphic: z.string().optional(),
    },
  );
}
