import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, mergeUpdateEndpoint, zUuid, type Ctx } from "./helpers.js";

const zTime = z.string().describe("Time of day, HH:MM (24h, store time zone)");

export function registerSettingsTools(server: McpServer, ctx: Ctx) {
  // ---------- Appearance ----------
  endpoint(server, ctx, "get_appearance_settings", "Get the app colour theme and light/dark mode.", "GET", "/api/v1/settings/appearance");
  endpoint(
    server,
    ctx,
    "update_appearance_settings",
    "Change the app colour theme and light/dark mode.",
    "PUT",
    "/api/v1/settings/appearance",
    { color_theme: z.string().optional(), custom_hex: z.string().optional().describe("#RRGGBB when color_theme is custom"), theme_mode: z.enum(["light", "dark", "system"]).optional() },
  );

  // ---------- Telegram ----------
  endpoint(server, ctx, "get_telegram_settings", "Get Telegram bot settings (connected?, what gets sent, owner chat ids).", "GET", "/api/v1/settings/telegram");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_telegram_settings",
    "Configure the Telegram bot used to send invoices and owner alerts.",
    "/api/v1/settings/telegram",
    "/api/v1/settings/telegram",
    {
      enabled: z.boolean().optional(),
      bot_token: z.string().optional().describe("Bot token from @BotFather (only to set or change it)"),
      disconnect: z.boolean().optional().describe("true removes the bot"),
      send_invoice_to_customer: z.boolean().optional(),
      send_for_pos: z.boolean().optional(),
      send_for_non_pos: z.boolean().optional(),
      notify_owner_on_invoice: z.boolean().optional(),
      owner_chat_ids: z.string().optional().describe("Comma-separated Telegram chat ids that receive owner alerts"),
    },
    { secretKeys: ["bot_token", "disconnect"] },
  );
  endpoint(server, ctx, "test_telegram", "Send a Telegram test message to a chat id.", "POST", "/api/v1/settings/telegram/test", { chat_id: z.string() });
  endpoint(server, ctx, "get_telegram_logs", "Recent Telegram delivery log.", "GET", "/api/v1/settings/telegram/logs");

  // ---------- WhatsApp invoice delivery ----------
  endpoint(server, ctx, "get_whatsapp_invoice_settings", "Get the automatic WhatsApp invoice delivery settings (template, variables, PDF link).", "GET", "/api/v1/settings/whatsapp-invoice");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_whatsapp_invoice_settings",
    "Configure automatic WhatsApp invoice delivery (approved template, variable mapping, PDF attachment).",
    "/api/v1/settings/whatsapp-invoice",
    "/api/v1/settings/whatsapp-invoice",
    {
      enabled: z.boolean().optional(),
      message_id: z.string().optional().describe("Approved WhatsApp template id/name"),
      language_code: z.string().optional().describe("Template language, e.g. en or en_US"),
      variable_mapping: z.string().optional().describe("JSON string mapping template variables to invoice fields"),
      store_display_name: z.string().optional(),
      template_body: z.string().optional(),
      no_loyalty_message_id: z.string().optional().describe("Template used for customers without loyalty"),
      no_loyalty_variable_mapping: z.string().optional(),
      no_loyalty_template_body: z.string().optional(),
      attach_pdf: z.boolean().optional(),
      public_base_url: z.string().optional().describe("Public base URL used to build PDF links"),
      country_code: z.string().optional().describe("Default country code, e.g. 91"),
      send_for_pos: z.boolean().optional(),
      send_for_non_pos: z.boolean().optional(),
      pdf_link_ttl_minutes: z.number().int().optional(),
    },
  );
  endpoint(server, ctx, "set_whatsapp_invoice_enabled", "Turn automatic WhatsApp invoice delivery on or off.", "PUT", "/api/v1/settings/whatsapp-invoice/enabled", { enabled: z.boolean() });
  endpoint(
    server,
    ctx,
    "test_whatsapp_invoice",
    "Send a test WhatsApp invoice message to a phone number.",
    "POST",
    "/api/v1/settings/whatsapp-invoice/test",
    { phone: z.string().describe("Phone with country code"), invoice_id: zUuid.optional().describe("Invoice to use (default: latest)") },
  );
  endpoint(
    server,
    ctx,
    "get_whatsapp_invoice_logs",
    "Recent WhatsApp invoice delivery log.",
    "GET",
    "/api/v1/settings/whatsapp-invoice/logs",
    { invoice_id: zUuid.optional(), limit: z.number().int().optional() },
  );

  // ---------- Party statements ----------
  endpoint(server, ctx, "get_party_statement_settings", "Get default period and WhatsApp/Telegram message settings for party statements.", "GET", "/api/v1/settings/party-statement");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_party_statement_settings",
    "Configure party statement defaults and the WhatsApp/Telegram message.",
    "/api/v1/settings/party-statement",
    "/api/v1/settings/party-statement",
    {
      default_period: z.string().optional().describe("this_month, last_month, last_30_days, custom_days, financial_year…"),
      default_period_days: z.number().int().optional(),
      whatsapp_message_id: z.string().optional(),
      whatsapp_language_code: z.string().optional(),
      whatsapp_variable_mapping: z.string().optional().describe("JSON string"),
      whatsapp_template_body: z.string().optional(),
      whatsapp_attach_pdf: z.boolean().optional(),
      telegram_message: z.string().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "test_party_statement",
    "Send a test party statement to a phone/chat.",
    "POST",
    "/api/v1/settings/party-statement/test",
    { channel: z.enum(["whatsapp", "telegram"]), phone: z.string().optional(), party_id: zUuid.optional(), from_date: z.string().optional(), to_date: z.string().optional() },
  );

  // ---------- Invoice custom fields ----------
  endpoint(server, ctx, "list_invoice_custom_fields", "List custom fields shown on invoices.", "GET", "/api/v1/settings/invoice-custom-fields");
  endpoint(
    server,
    ctx,
    "create_invoice_custom_field",
    "Add a custom field to invoices (e.g. Vehicle No., PO No.).",
    "POST",
    "/api/v1/settings/invoice-custom-fields",
    {
      label: z.string(),
      field_key: z.string().describe("Machine key, e.g. vehicle_no"),
      field_type: z.enum(["text", "number", "date", "boolean"]).optional(),
      is_required: z.boolean().optional(),
      show_on_pdf: z.boolean().optional(),
      sort_order: z.number().int().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "update_invoice_custom_field",
    "Update an invoice custom field.",
    "PUT",
    "/api/v1/settings/invoice-custom-fields/:id",
    {
      id: zUuid,
      label: z.string(),
      field_key: z.string(),
      field_type: z.enum(["text", "number", "date", "boolean"]).optional(),
      is_required: z.boolean().optional(),
      show_on_pdf: z.boolean().optional(),
      sort_order: z.number().int().optional(),
    },
  );
  endpoint(server, ctx, "delete_invoice_custom_field", "Delete an invoice custom field.", "DELETE", "/api/v1/settings/invoice-custom-fields/:id", { id: zUuid });

  // ---------- CA report sharing ----------
  endpoint(server, ctx, "list_ca_sharing", "List chartered accountants the reports are shared with.", "GET", "/api/v1/settings/ca-sharing");
  endpoint(
    server,
    ctx,
    "create_ca_sharing",
    "Share reports with a chartered accountant.",
    "POST",
    "/api/v1/settings/ca-sharing",
    { ca_email: z.string().email(), ca_name: z.string().optional(), access_level: z.enum(["read_only", "full_access"]).optional(), is_active: z.boolean().optional(), notes: z.string().optional() },
  );
  endpoint(
    server,
    ctx,
    "update_ca_sharing",
    "Update a CA sharing entry.",
    "PUT",
    "/api/v1/settings/ca-sharing/:id",
    { id: zUuid, ca_email: z.string().email(), ca_name: z.string().optional(), access_level: z.enum(["read_only", "full_access"]).optional(), is_active: z.boolean().optional(), notes: z.string().optional() },
  );
  endpoint(server, ctx, "delete_ca_sharing", "Stop sharing reports with a CA.", "DELETE", "/api/v1/settings/ca-sharing/:id", { id: zUuid });

  // ---------- Sale discount (automatic bill discount) ----------
  endpoint(server, ctx, "get_sale_discount_settings", "Get the automatic sale discount rule.", "GET", "/api/v1/sale-discount-settings");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_sale_discount_settings",
    "Configure the automatic sale discount rule applied at billing.",
    "/api/v1/sale-discount-settings",
    "/api/v1/sale-discount-settings",
    {
      is_enabled: z.boolean().optional(),
      mode: z.enum(["auto", "manual"]).optional().describe("auto = applied automatically at billing; manual = cashier applies it"),
      discount_type: z.enum(["percent", "amount"]).optional(),
      discount_value: z.number().optional(),
      min_sale_amount: z.number().optional(),
      max_discount_amount: z.number().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "list_discount_transactions",
    "List sales where discounts were applied.",
    "GET",
    "/api/v1/discounts/transactions",
    { from: z.string().optional(), to: z.string().optional(), type: z.string().optional(), search: z.string().optional(), page: z.number().int().optional(), per_page: z.number().int().optional() },
  );

  // ---------- Attendance reminder ----------
  endpoint(server, ctx, "get_attendance_reminder_settings", "Get the staff attendance reminder settings.", "GET", "/api/v1/settings/attendance-reminder");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_attendance_reminder_settings",
    "Configure the daily staff attendance reminder.",
    "/api/v1/settings/attendance-reminder",
    "/api/v1/settings/attendance-reminder",
    { enabled: z.boolean().optional(), reminder_time: zTime.optional(), timezone: z.string().optional().describe("IANA zone, e.g. Asia/Kolkata"), remind_later_minutes: z.number().int().optional() },
  );

  // ---------- Weighing scale ----------
  endpoint(server, ctx, "get_weighing_scale_settings", "Get weighing-scale (serial/CSV) integration settings.", "GET", "/api/v1/settings/weighing-scale");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_weighing_scale_settings",
    "Configure the weighing-scale integration used at POS and billing.",
    "/api/v1/settings/weighing-scale",
    "/api/v1/settings/weighing-scale",
    {
      enabled: z.boolean().optional(),
      connection: z.string().optional().describe("serial, usb, csv…"),
      protocol: z.string().optional(),
      baud_rate: z.number().int().optional(),
      data_bits: z.number().int().optional(),
      stop_bits: z.number().int().optional(),
      parity: z.string().optional(),
      scale_weight_unit: z.string().optional().describe("kg or g"),
      decimal_places: z.number().int().optional(),
      min_weight: z.number().optional(),
      tare_weight: z.number().optional(),
      stable_readings_required: z.number().int().optional(),
      require_stable_weight: z.boolean().optional(),
      auto_apply_on_pos: z.boolean().optional(),
      auto_apply_on_invoice: z.boolean().optional(),
      csv_import_enabled: z.boolean().optional(),
      csv_has_header: z.boolean().optional(),
      csv_delimiter: z.string().optional(),
      csv_item_match_field: z.string().optional(),
      csv_item_code_column: z.string().optional(),
      csv_plu_column: z.string().optional(),
      csv_slug_column: z.string().optional(),
    },
  );

  // ---------- Users ----------
  endpoint(
    server,
    ctx,
    "reset_user_password",
    "Reset a business user's password (they get a temporary password and must change it at next login).",
    "POST",
    "/api/v1/settings/users/:id/reset-password",
    { id: zUuid },
    { destructive: true },
  );
}
