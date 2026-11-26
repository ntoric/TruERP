import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, fileUploadEndpoint, zUuid, zPage, zPerPage, type Ctx } from "./helpers.js";

export function registerMigrationTools(server: McpServer, ctx: Ctx) {
  // ---- Migration Jobs ----
  endpoint(
    server,
    ctx,
    "list_migration_jobs",
    "List asynchronous data migration/import jobs (super admin).",
    "GET",
    "/api/v1/migration/jobs",
    {
      page: zPage,
      per_page: zPerPage,
    },
  );
  endpoint(server, ctx, "get_migration_job", "Get status and row counts of a migration job by ID (super admin).", "GET", "/api/v1/migration/jobs/:id", { id: zUuid });
  fileUploadEndpoint(
    server,
    ctx,
    "enqueue_migration_job",
    "Enqueue an asynchronous import job for a large file (super admin). Poll get_migration_job for progress. Pass CSV text as csv_data, or a ZIP/Excel file as file_base64 + file_name.",
    "/api/v1/migration/jobs",
    {
      kind: z
        .string()
        .describe("Importer: categories, expense-categories, inventory, parties, sales, sales-items, purchase-bills, purchase-items, payments, expenses, bank-accounts, cash-transactions, staff, users, stock-summary, daybook, mybillbook, invoices…"),
      options: z.record(z.string()).optional().describe("Extra importer options sent as form fields, e.g. {default_status:'paid', snapshot_html:'true'}"),
    },
  );

  // ---- CSV importers (multipart upload; pass the CSV text as csv_data) ----
  fileUploadEndpoint(server, ctx, "import_categories_csv", "Import product categories via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/categories/import/csv");
  fileUploadEndpoint(server, ctx, "import_expense_categories_csv", "Import expense categories via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/expense-categories/import/csv");
  fileUploadEndpoint(server, ctx, "import_inventory_csv", "Import inventory / products via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/inventory/import/csv");
  fileUploadEndpoint(server, ctx, "import_bank_accounts_csv", "Import bank accounts via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/bank-accounts/import/csv");
  fileUploadEndpoint(server, ctx, "import_cash_transactions_csv", "Import cash ledger transactions via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/cash-transactions/import/csv");
  fileUploadEndpoint(server, ctx, "import_users_csv", "Import users via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/users/import/csv");
  fileUploadEndpoint(server, ctx, "import_staff_csv", "Import staff employees via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/staff/import/csv");
  fileUploadEndpoint(server, ctx, "import_stock_summary_csv", "Import stock summary opening balance via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/stock-summary/import/csv");
  fileUploadEndpoint(server, ctx, "import_batched_items_csv", "Import batched items via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/batched-items/import/csv");
  fileUploadEndpoint(server, ctx, "import_purchase_payments_csv", "Import purchase bill payments via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/purchase-payments/import/csv");
  fileUploadEndpoint(server, ctx, "import_purchase_items_csv", "Import purchase line items via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/purchase-items/import/csv");
  fileUploadEndpoint(server, ctx, "import_sales_items_csv", "Import sales line items via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/sales-items/import/csv");
  fileUploadEndpoint(server, ctx, "import_sales_links_csv", "Import sales invoice link metadata via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/sales-links/import/csv");
  fileUploadEndpoint(server, ctx, "import_sales_csv", "Import sales transactions via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/sales/import/csv");
  fileUploadEndpoint(server, ctx, "import_purchase_returns_csv", "Import purchase returns via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/purchase-returns/import/csv");
  fileUploadEndpoint(server, ctx, "import_sales_returns_csv", "Import sales returns via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/sales-returns/import/csv");
  fileUploadEndpoint(server, ctx, "import_cash_bank_statement_csv", "Import cash & bank statement entries via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/cash-bank-statement/import/csv");
  fileUploadEndpoint(server, ctx, "import_daybook_csv", "Import daybook rows via CSV payload (super admin). Pass the CSV text as csv_data.", "/api/v1/migration/daybook/import/csv");

  fileUploadEndpoint(
    server,
    ctx,
    "import_mybillbook_zip",
    "Migrate data from a myBillBook export ZIP (file_base64 + file_name ending .zip). Large files: prefer enqueue_migration_job with kind=mybillbook.",
    "/api/v1/migration/mybillbook",
    { options: z.record(z.string()).optional().describe("Importer options sent as form fields, e.g. {snapshot_html:'true'}") },
    { defaultFileName: "mybillbook.zip" },
  );
}
