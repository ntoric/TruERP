import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, zUuid, zFromToDate, type Ctx } from "./helpers.js";

export function registerComplianceTools(server: McpServer, ctx: Ctx) {
  // ---------- Audit log (compliance view) ----------
  endpoint(
    server,
    ctx,
    "list_compliance_audit_logs",
    "Compliance audit trail of changes (who did what, when).",
    "GET",
    "/api/v1/compliance/audit-logs",
    { action: z.string().optional().describe("create, update, delete, login…"), entity_type: z.string().optional(), ...zFromToDate },
  );
  endpoint(server, ctx, "get_compliance_audit_stats", "Counts of compliance audit events by action and entity.", "GET", "/api/v1/compliance/audit-logs/stats");

  // ---------- Roles & permissions ----------
  endpoint(server, ctx, "list_permissions", "List every permission that can be granted to a role.", "GET", "/api/v1/compliance/permissions");
  endpoint(server, ctx, "list_roles", "List custom roles and their permissions.", "GET", "/api/v1/compliance/roles");
  endpoint(
    server,
    ctx,
    "create_role",
    "Create a custom role with a set of permissions.",
    "POST",
    "/api/v1/compliance/roles",
    { name: z.string(), description: z.string().optional(), permissions: z.array(z.string()).describe("Permission keys from list_permissions") },
  );
  endpoint(
    server,
    ctx,
    "update_role",
    "Update a custom role (name, description, active flag, permissions).",
    "PUT",
    "/api/v1/compliance/roles/:id",
    { id: zUuid, name: z.string().optional(), description: z.string().optional(), is_active: z.boolean().optional(), permissions: z.array(z.string()).optional() },
  );
  endpoint(server, ctx, "delete_role", "Delete a custom role.", "DELETE", "/api/v1/compliance/roles/:id", { id: zUuid });

  // ---------- IP restrictions ----------
  endpoint(server, ctx, "list_ip_restrictions", "List IP allow/deny rules.", "GET", "/api/v1/compliance/ip-restrictions");
  endpoint(
    server,
    ctx,
    "create_ip_restriction",
    "Add an IP allow or deny rule. Careful: a wrong allow-list can lock users out.",
    "POST",
    "/api/v1/compliance/ip-restrictions",
    { ip_address: z.string().describe("IP or CIDR, e.g. 203.0.113.7 or 10.0.0.0/8"), description: z.string().optional(), is_allowed: z.boolean().describe("true = allow, false = deny") },
  );
  endpoint(server, ctx, "delete_ip_restriction", "Remove an IP allow/deny rule.", "DELETE", "/api/v1/compliance/ip-restrictions/:id", { id: zUuid });

  // ---------- Backups ----------
  endpoint(server, ctx, "list_compliance_backups", "List compliance data backups.", "GET", "/api/v1/compliance/backups");
  endpoint(
    server,
    ctx,
    "create_compliance_backup",
    "Create a compliance data backup.",
    "POST",
    "/api/v1/compliance/backups",
    { type: z.enum(["full", "incremental"]), description: z.string().optional() },
  );
  endpoint(
    server,
    ctx,
    "restore_compliance_backup",
    "Restore data from a compliance backup. Overwrites current data — confirm with the user first.",
    "POST",
    "/api/v1/compliance/backups/:id/restore",
    { id: zUuid },
    { destructive: true },
  );

  // ---------- GDPR / data requests ----------
  endpoint(server, ctx, "list_gdpr_requests", "List data export/deletion (GDPR) requests.", "GET", "/api/v1/compliance/gdpr-requests");
  endpoint(
    server,
    ctx,
    "create_gdpr_request",
    "File a data export or deletion request.",
    "POST",
    "/api/v1/compliance/gdpr-requests",
    { request_type: z.string().describe("export or delete"), reason: z.string().optional() },
  );
  endpoint(server, ctx, "process_gdpr_request", "Process (fulfil) a pending GDPR request.", "PUT", "/api/v1/compliance/gdpr-requests/:id/process", { id: zUuid }, { destructive: true });
}
