import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, downloadEndpoint, mergeUpdateEndpoint, zUuid, zPage, zPerPage, zSearch, type Ctx } from "./helpers.js";

const zOrderStatus = z.enum(["pending", "confirmed", "processing", "dispatched", "delivered", "cancelled"]);

export function registerB2BShopTools(server: McpServer, ctx: Ctx) {
  // ---------- Settings ----------
  endpoint(server, ctx, "get_b2b_shop_settings", "Get the B2B online shop settings (enabled, slug/public URL, display options, minimum order).", "GET", "/api/v1/b2b-shop/settings");
  mergeUpdateEndpoint(
    server,
    ctx,
    "update_b2b_shop_settings",
    "Update the B2B online shop settings.",
    "/api/v1/b2b-shop/settings",
    "/api/v1/b2b-shop/settings",
    {
      is_enabled: z.boolean().optional(),
      slug: z.string().optional().describe("Public shop URL slug"),
      shop_name: z.string().optional(),
      tagline: z.string().optional(),
      announcement: z.string().optional(),
      contact_phone: z.string().optional(),
      contact_email: z.string().optional(),
      min_order_value: z.number().optional(),
      show_stock: z.boolean().optional(),
      show_price: z.boolean().optional(),
      allow_backorders: z.boolean().optional(),
      hide_out_of_stock: z.boolean().optional(),
      allow_new_buyers: z.boolean().optional(),
      require_delivery_address: z.boolean().optional(),
      terms: z.string().optional(),
    },
  );

  // ---------- Catalogue ----------
  endpoint(
    server,
    ctx,
    "list_b2b_catalog",
    "List products with their B2B shop listing (listed?, B2B price, min order qty, featured) plus catalogue totals.",
    "GET",
    "/api/v1/b2b-shop/catalog",
    {
      search: zSearch,
      category: z.string().optional(),
      filter: z.string().optional().describe("listed | unlisted | in_stock | featured"),
      page: zPage,
      per_page: zPerPage,
    },
  );
  endpoint(
    server,
    ctx,
    "upsert_b2b_catalog_item",
    "List/unlist a product in the B2B shop and set its B2B price, minimum order quantity, featured flag and description.",
    "PUT",
    "/api/v1/b2b-shop/catalog/:product_id",
    {
      product_id: zUuid,
      is_listed: z.boolean().optional(),
      b2b_price: z.number().optional().describe("Price shown to B2B buyers (default: sale price)"),
      min_order_qty: z.number().optional(),
      is_featured: z.boolean().optional(),
      description: z.string().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "bulk_update_b2b_catalog",
    "Bulk list/unlist products in the B2B shop.",
    "POST",
    "/api/v1/b2b-shop/catalog/bulk",
    {
      action: z.enum(["list", "unlist", "list_in_stock"]).describe("list_in_stock lists every product that has stock (product_ids ignored)"),
      product_ids: z.array(zUuid).optional(),
    },
  );
  endpoint(server, ctx, "get_b2b_catalog_images", "List the images available for a product's B2B listing.", "GET", "/api/v1/b2b-shop/catalog/:product_id/images", { product_id: zUuid });
  endpoint(
    server,
    ctx,
    "set_b2b_catalog_main_image",
    "Choose which product image is the main image in the B2B shop.",
    "PUT",
    "/api/v1/b2b-shop/catalog/:product_id/image",
    { product_id: zUuid, image_url: z.string().describe("One of the URLs from get_b2b_catalog_images") },
  );

  // ---------- Orders ----------
  endpoint(
    server,
    ctx,
    "list_b2b_orders",
    "List orders placed by B2B buyers in the online shop.",
    "GET",
    "/api/v1/b2b-shop/orders",
    { status: zOrderStatus.optional(), page: zPage, per_page: zPerPage },
  );
  endpoint(server, ctx, "list_b2b_pending_items", "Item-wise quantities still to fulfil across open B2B orders.", "GET", "/api/v1/b2b-shop/orders/pending-items", { page: zPage, per_page: zPerPage });
  endpoint(server, ctx, "get_b2b_order", "Get a B2B order with its items and buyer.", "GET", "/api/v1/b2b-shop/orders/:id", { id: zUuid });
  endpoint(
    server,
    ctx,
    "update_b2b_order",
    "Edit a B2B order's items (quantity, unit price) and internal notes before it is fulfilled.",
    "PUT",
    "/api/v1/b2b-shop/orders/:id",
    {
      id: zUuid,
      internal_notes: z.string().optional(),
      items: z
        .array(z.object({ id: zUuid.describe("Order item id"), quantity: z.number(), unit_price: z.number().optional() }).passthrough())
        .optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "update_b2b_order_status",
    "Move a B2B order through its workflow (pending → confirmed → processing → dispatched → delivered, or cancelled).",
    "PATCH",
    "/api/v1/b2b-shop/orders/:id/status",
    { id: zUuid, status: zOrderStatus, note: z.string().optional() },
  );
  endpoint(server, ctx, "create_b2b_order_estimate", "Create a quotation/estimate from a B2B order.", "POST", "/api/v1/b2b-shop/orders/:id/estimate", { id: zUuid });
  endpoint(server, ctx, "delete_b2b_order", "Delete a B2B order.", "DELETE", "/api/v1/b2b-shop/orders/:id", { id: zUuid });
  downloadEndpoint(
    server,
    ctx,
    "export_b2b_orders",
    "Export B2B orders as a spreadsheet.",
    "/api/v1/b2b-shop/orders/export",
    {
      format: z.enum(["csv", "excel"]).optional(),
      status: zOrderStatus.optional(),
      view: z.string().optional().describe("orders (one row per order) or items (one row per item)"),
    },
    "b2b-orders.xlsx",
  );
}
