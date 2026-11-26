import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import type { Ctx } from "./helpers.js";
import { installToolList, scopedServer, type ToolFilter } from "../registry.js";
import { registerSearchTools } from "./search_fetch.js";
import { registerCoreTools } from "./core.js";
import { registerPartyTools } from "./parties.js";
import { registerProductTools } from "./products.js";
import { registerInventoryTools } from "./inventory.js";
import { registerPurchaseTools } from "./purchase.js";
import { registerSalesTools } from "./sales.js";
import { registerMoneyTools } from "./money.js";
import { registerCashBankTools } from "./cashbank.js";
import { registerReportTools } from "./reports.js";
import { registerHRTools } from "./hr.js";
import { registerAccountingTools } from "./accounting.js";
import { registerMiscTools } from "./misc.js";
import { registerMarketingTools } from "./marketing.js";
import { registerDeveloperTools } from "./developer.js";
import { registerAuditTools } from "./audit.js";
import { registerAdminNotificationTools } from "./admin_notifications.js";
import { registerSupportPortalTools } from "./support_portal.js";
import { registerPrinterDocsTools } from "./printer_docs.js";
import { registerMigrationTools } from "./migration.js";
import { registerUserMgmtTools } from "./user_mgmt.js";
import { registerOAuthTools } from "./oauth_tools.js";
import { registerB2BShopTools } from "./b2b_shop.js";
import { registerComplianceTools } from "./compliance.js";
import { registerNotificationTools } from "./notifications.js";
import { registerSettingsTools } from "./settings.js";
import { registerCustomerTools } from "./customer.js";
import { registerStaffChatTools } from "./staff_chat.js";

type Register = (server: McpServer, ctx: Ctx) => void;

/** Toolset name → module. The name is what ?toolsets= / MCP_TOOLSETS select. */
export const TOOLSETS: [string, Register][] = [
  ["search", registerSearchTools],
  ["core", registerCoreTools],
  ["parties", registerPartyTools],
  ["products", registerProductTools],
  ["inventory", registerInventoryTools],
  ["purchase", registerPurchaseTools],
  ["sales", registerSalesTools],
  ["money", registerMoneyTools],
  ["cashbank", registerCashBankTools],
  ["reports", registerReportTools],
  ["hr", registerHRTools],
  ["accounting", registerAccountingTools],
  ["misc", registerMiscTools],
  ["marketing", registerMarketingTools],
  ["developer", registerDeveloperTools],
  ["audit", registerAuditTools],
  ["admin_notifications", registerAdminNotificationTools],
  ["support_portal", registerSupportPortalTools],
  ["printer_docs", registerPrinterDocsTools],
  ["migration", registerMigrationTools],
  ["user_mgmt", registerUserMgmtTools],
  ["oauth", registerOAuthTools],
  ["b2b_shop", registerB2BShopTools],
  ["compliance", registerComplianceTools],
  ["notifications", registerNotificationTools],
  ["settings", registerSettingsTools],
  ["customer", registerCustomerTools],
  ["staff_chat", registerStaffChatTools],
];

/** Register the tools allowed by filter; returns their names. */
export function registerAllTools(server: McpServer, ctx: Ctx, filter: ToolFilter = {}): string[] {
  const registered: string[] = [];
  for (const [toolset, register] of TOOLSETS) {
    register(scopedServer(server, toolset, filter, registered), ctx);
  }
  installToolList(server, registered);
  return registered;
}
