import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, zUuid, zDate, type Ctx } from "./helpers.js";

export function registerNotificationTools(server: McpServer, ctx: Ctx) {
  endpoint(
    server,
    ctx,
    "create_notification",
    "Create a notification (optionally scheduled) for the business, delivered on the chosen channels.",
    "POST",
    "/api/v1/notifications",
    {
      type: z.string().describe("e.g. payment_due, low_stock, custom"),
      title: z.string(),
      message: z.string(),
      channels: z.string().describe("Comma-separated channels: internal, email, sms, whatsapp (e.g. 'internal,email')"),
      related_id: zUuid.optional().describe("Related record (invoice, party…)"),
      related_type: z.string().optional(),
      priority: z.enum(["low", "normal", "high", "urgent"]).optional(),
      scheduled_at: zDate.optional(),
    },
  );
  endpoint(server, ctx, "get_notification", "Get one notification.", "GET", "/api/v1/notifications/:id", { id: zUuid });
  endpoint(server, ctx, "send_notification", "Send (or resend) a notification now on its channels.", "POST", "/api/v1/notifications/:id/send", { id: zUuid });
  endpoint(server, ctx, "delete_notification", "Delete a notification.", "DELETE", "/api/v1/notifications/:id", { id: zUuid });

  // ---------- Preferences ----------
  endpoint(server, ctx, "get_notification_preferences", "Per-type notification preferences (which channels, lead days).", "GET", "/api/v1/notifications/preferences");
  endpoint(
    server,
    ctx,
    "update_notification_preference",
    "Update the preference for one notification type.",
    "PUT",
    "/api/v1/notifications/preferences/:type",
    {
      type: z.string().describe("Notification type, as listed by get_notification_preferences"),
      is_enabled: z.boolean().optional(),
      email_enabled: z.boolean().optional(),
      sms_enabled: z.boolean().optional(),
      whatsapp_enabled: z.boolean().optional(),
      internal_enabled: z.boolean().optional(),
      lead_days: z.number().int().optional().describe("Days before the due date to notify"),
    },
  );

  // ---------- Templates ----------
  endpoint(server, ctx, "list_notification_templates", "List notification message templates.", "GET", "/api/v1/notifications/templates");
  endpoint(
    server,
    ctx,
    "create_notification_template",
    "Create a notification template. Bodies may use placeholders such as {{party_name}}, {{amount}}, {{due_date}}.",
    "POST",
    "/api/v1/notifications/templates",
    { name: z.string(), type: z.string(), subject: z.string().optional(), body: z.string(), sms_body: z.string().optional(), whatsapp_body: z.string().optional() },
  );
  endpoint(
    server,
    ctx,
    "update_notification_template",
    "Update a notification template.",
    "PUT",
    "/api/v1/notifications/templates/:id",
    {
      id: zUuid,
      name: z.string().optional(),
      subject: z.string().optional(),
      body: z.string().optional(),
      sms_body: z.string().optional(),
      whatsapp_body: z.string().optional(),
      is_active: z.boolean().optional(),
    },
  );
  endpoint(server, ctx, "delete_notification_template", "Delete a notification template.", "DELETE", "/api/v1/notifications/templates/:id", { id: zUuid });
}
