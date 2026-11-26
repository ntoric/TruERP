import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, downloadEndpoint, custom, zUuid, mergeUpdateEndpoint, type Ctx } from "./helpers.js";

export function registerDeveloperTools(server: McpServer, ctx: Ctx) {
  // ---- Developer Settings ----
  endpoint(server, ctx, "get_developer_settings", "Get platform developer configuration (super admin).", "GET", "/api/v1/developer-settings");
  endpoint(
    server,
    ctx,
    "update_developer_settings",
    "Update platform developer configuration (super admin).",
    "PUT",
    "/api/v1/developer-settings",
    {
      smtp_host: z.string().optional(),
      smtp_port: z.number().int().optional(),
      smtp_username: z.string().optional(),
      smtp_password: z.string().optional(),
      smtp_from_email: z.string().optional(),
      smtp_from_name: z.string().optional(),
      smtp_encryption: z.string().optional(),
      twilio_account_sid: z.string().optional(),
      twilio_auth_token: z.string().optional(),
      twilio_from_number: z.string().optional(),
      whatsapp_access_token: z.string().optional(),
      whatsapp_phone_number_id: z.string().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "test_developer_email",
    "Test email server connection and sending.",
    "POST",
    "/api/v1/developer-settings/test-email",
    { to_email: z.string().email() },
  );
  endpoint(
    server,
    ctx,
    "test_developer_whatsapp",
    "Test WhatsApp API connection and message sending.",
    "POST",
    "/api/v1/developer-settings/test-whatsapp",
    { to_phone: z.string() },
  );
  endpoint(
    server,
    ctx,
    "test_developer_sms",
    "Test SMS gateway connection and message sending.",
    "POST",
    "/api/v1/developer-settings/test-sms",
    { to_phone: z.string() },
  );

  // ---- DB Maintenance ----
  endpoint(server, ctx, "get_db_maintenance_settings", "Get database maintenance (VACUUM/bloat cleanup) settings.", "GET", "/api/v1/developer-settings/db-maintenance");
  endpoint(
    server,
    ctx,
    "update_db_maintenance_settings",
    "Update database maintenance schedule and settings.",
    "PUT",
    "/api/v1/developer-settings/db-maintenance",
    {
      enabled: z.boolean().optional(),
      schedule_time_ist: z.string().optional(),
      vacuum_full: z.boolean().optional(),
    },
  );
  endpoint(server, ctx, "run_db_maintenance_now", "Trigger database maintenance (VACUUM / re-index) immediately.", "POST", "/api/v1/developer-settings/db-maintenance/run-now");

  // ---- DB Backups ----
  endpoint(server, ctx, "get_db_backup_settings", "Get database backup schedule and cloud storage destination settings.", "GET", "/api/v1/developer-settings/db-backup");
  endpoint(
    server,
    ctx,
    "update_db_backup_settings",
    "Update database backup settings and cloud destination (S3/Mega/Google Drive).",
    "PUT",
    "/api/v1/developer-settings/db-backup",
    {
      enabled: z.boolean().optional(),
      frequency: z.string().optional().describe("daily, weekly, monthly"),
      destination_type: z.string().optional().describe("local, s3, gdrive, mega"),
      retention_days: z.number().int().optional(),
    },
  );
  endpoint(server, ctx, "run_db_backup_now", "Trigger a database backup snapshot immediately.", "POST", "/api/v1/developer-settings/db-backup/run-now");
  endpoint(server, ctx, "test_db_backup_destination", "Test connection to the configured database backup cloud destination.", "POST", "/api/v1/developer-settings/db-backup/test-destination");

  custom(
    server,
    "download_db_backup_record",
    "Download a database backup archive file by record ID (returns base64 encoded archive).",
    { id: zUuid },
    async ({ id }) => {
      const { base64, mimeType } = await ctx.api.download(`/api/v1/developer-settings/db-backup/records/${id}/download`);
      return {
        id,
        mimeType,
        base64Length: base64.length,
        base64Data: base64,
      };
    },
    { readOnly: true },
  );

  endpoint(server, ctx, "delete_db_backup_record", "Delete a database backup record and its archive file.", "DELETE", "/api/v1/developer-settings/db-backup/records/:id", { id: zUuid }, { destructive: true });

  // ---------- Integrations ----------
  endpoint(server, ctx, "get_integrations_overview", "Which integrations are configured (AI, WhatsApp gateway, e-mail, SMS, Telegram…).", "GET", "/api/v1/developer-settings/integrations");
  endpoint(server, ctx, "get_ai_integration", "Get the AI provider settings (used for AI HSN search and AI bill parsing). Keys are masked.", "GET", "/api/v1/developer-settings/integrations/ai");
  const zAI = {
    enable_ai_hsn_search: z.boolean().optional(),
    enable_ai_bill_parsing: z.boolean().optional(),
    provider: z.string().optional().describe("openai, anthropic, gemini, openrouter, ollama, custom"),
    model: z.string().optional(),
    base_url: z.string().optional().describe("For custom/OpenAI-compatible providers"),
    api_key: z.string().optional().describe("Only to set or change the key"),
    clear_api_key: z.boolean().optional(),
    gemini_api_key: z.string().optional(),
    clear_gemini_api_key: z.boolean().optional(),
  };
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_ai_integration",
    "Configure the AI provider used for AI HSN search and AI bill parsing.",
    "/api/v1/developer-settings/integrations/ai",
    "/api/v1/developer-settings/integrations/ai",
    zAI,
    { secretKeys: ["api_key", "gemini_api_key", "clear_api_key", "clear_gemini_api_key"] },
  );
  endpoint(server, ctx, "list_ai_models", "List models available from an AI provider (uses the saved key unless api_key is given).", "POST", "/api/v1/developer-settings/integrations/ai/models", zAI, { readOnly: true });
  endpoint(server, ctx, "test_ai_integration", "Send a test request to the AI provider.", "POST", "/api/v1/developer-settings/integrations/ai/test", zAI, { readOnly: true });
  endpoint(server, ctx, "get_whatsapp_gateway_integration", "Get the WhatsApp gateway settings (provider, phone number id). Keys are masked.", "GET", "/api/v1/developer-settings/integrations/whatsapp-gateway");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_whatsapp_gateway_integration",
    "Configure the WhatsApp gateway used for invoices, statements and campaigns.",
    "/api/v1/developer-settings/integrations/whatsapp-gateway",
    "/api/v1/developer-settings/integrations/whatsapp-gateway",
    {
      provider: z.string().optional().describe("e.g. meta, twilio, gupshup, wati"),
      api_key: z.string().optional().describe("Only to set or change the key"),
      clear_api_key: z.boolean().optional(),
      phone_number_id: z.string().optional(),
      account_sid: z.string().optional(),
    },
    { secretKeys: ["api_key", "clear_api_key"] },
  );
  downloadEndpoint(
    server,
    ctx,
    "download_db_backup",
    "Download a stored database backup file by record id (super admin). Large backups exceed the download limit; fetch them from the storage destination instead.",
    "/api/v1/developer-settings/db-backup/records/:id/download",
    { id: zUuid },
    "backup.dump",
  );
}
