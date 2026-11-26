import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import type { TrueRPClient } from "../client.js";

/** Staff chat connections (staff_chat-scope agent + X-Chat-Identity header). */
export interface ChatContext {
  /** The agent platform's own token (staff_chat scope); updated as it refreshes. */
  agentToken: string;
  /** The chat's channel-verified identity, e.g. "telegram:123,phone:+91…" (may be empty). */
  identity: string;
  /** Forget the cached staff token after linking or unlinking. */
  reset: () => void;
}

export type Ctx = { api: TrueRPClient; chat?: ChatContext };

type Method = "GET" | "POST" | "PUT" | "PATCH" | "DELETE";

const MAX_RESULT_CHARS = parseInt(process.env.MCP_MAX_RESULT_CHARS || "60000", 10) || 60000;
/** per_page applied to list tools when the model gives neither page nor per_page (0 = backend default: full list). */
export const DEFAULT_PAGE_SIZE = Math.max(0, parseInt(process.env.MCP_DEFAULT_PAGE_SIZE ?? "25", 10) || 0);
const MAX_DOWNLOAD_BYTES = (parseInt(process.env.MCP_MAX_DOWNLOAD_MB || "10", 10) || 10) * 1024 * 1024;
const MAX_UPLOAD_BYTES = (parseInt(process.env.MCP_MAX_UPLOAD_MB || "20", 10) || 20) * 1024 * 1024;

export function asResult(data: unknown) {
  let text = typeof data === "string" ? data : JSON.stringify(data, null, 2);
  if (text.length > MAX_RESULT_CHARS) {
    text =
      text.slice(0, MAX_RESULT_CHARS) +
      `\n…[truncated at ${MAX_RESULT_CHARS} characters — narrow the query (filters, date range) or use page/per_page]`;
  }
  return { content: [{ type: "text" as const, text }] };
}

export function asError(err: unknown) {
  const message = err instanceof Error ? err.message : String(err);
  return { content: [{ type: "text" as const, text: `Error: ${message}` }], isError: true };
}

/** Replace :param placeholders in a path with values from args. */
export function fillPath(path: string, args: Record<string, unknown>): { path: string; rest: Record<string, unknown> } {
  const rest = { ...args };
  const filled = path.replace(/:([A-Za-z0-9_-]+)/g, (_, key: string) => {
    // Hyphenated route params (:product-id) map to underscored args (product_id).
    const argKey = key in rest ? key : key.replace(/-/g, "_");
    const v = rest[argKey];
    delete rest[argKey];
    if (v === undefined || v === null || v === "") throw new Error(`Missing path parameter: ${key}`);
    return encodeURIComponent(String(v));
  });
  return { path: filled, rest };
}

export interface ToolOpts {
  /** Marks the tool read-only in MCP annotations. */
  readOnly?: boolean;
  /** Marks the tool destructive in MCP annotations. */
  destructive?: boolean;
  /** Marks the tool idempotent in MCP annotations. */
  idempotent?: boolean;
  /** Force where non-path params go. Default: GET/DELETE→query, others→body. */
  paramStyle?: "auto" | "query" | "body";
  /** Short human title (shown by ChatGPT / Claude). */
  title?: string;
}

function annotationsFor(method: Method | "CUSTOM", opts: ToolOpts) {
  const readOnly = opts.readOnly ?? method === "GET";
  return {
    title: opts.title,
    readOnlyHint: readOnly,
    destructiveHint: readOnly ? false : (opts.destructive ?? method === "DELETE"),
    idempotentHint: opts.idempotent ?? (readOnly || method === "PUT" || method === "DELETE"),
    // Tools only reach this TruERP instance, not the open web.
    openWorldHint: false,
  };
}

/**
 * Register one MCP tool backed by a single REST endpoint.
 * Path params (:id) are pulled from args; remaining args become the query
 * string for GET/DELETE or the JSON body for POST/PUT/PATCH.
 */
export function endpoint(
  server: McpServer,
  ctx: Ctx,
  name: string,
  description: string,
  method: Method,
  path: string,
  shape: Record<string, z.ZodTypeAny> = {},
  opts: ToolOpts = {},
) {
  const paginated = method === "GET" && "per_page" in shape && "page" in shape;
  server.registerTool(
    name,
    {
      description,
      inputSchema: shape,
      annotations: annotationsFor(method, opts),
    },
    async (args: Record<string, unknown>) => {
      try {
        const { path: filled, rest } = fillPath(path, args);
        const style = opts.paramStyle ?? "auto";
        const toQuery = style === "query" || (style === "auto" && (method === "GET" || method === "DELETE"));
        const params = Object.fromEntries(Object.entries(rest).filter(([, v]) => v !== undefined));
        if (paginated && DEFAULT_PAGE_SIZE > 0 && params.page === undefined && params.per_page === undefined) {
          params.page = 1;
          params.per_page = DEFAULT_PAGE_SIZE;
        }
        let data: unknown;
        switch (method) {
          case "GET":
            data = await ctx.api.get(filled, params);
            break;
          case "DELETE":
            data = await ctx.api.del(filled, params);
            break;
          case "POST":
            data = toQuery ? await ctx.api.post(filled, undefined, params) : await ctx.api.post(filled, params);
            break;
          case "PUT":
            data = toQuery ? await ctx.api.request("PUT", filled, { query: params }) : await ctx.api.put(filled, params);
            break;
          case "PATCH":
            data = toQuery ? await ctx.api.request("PATCH", filled, { query: params }) : await ctx.api.patch(filled, params);
            break;
        }
        return asResult(data ?? { ok: true });
      } catch (err) {
        return asError(err);
      }
    },
  );
}

/**
 * Register a tool that downloads a binary endpoint (PDF/Excel/CSV/ZIP) and
 * returns it as an embedded base64 resource. POST downloads send the
 * non-path args as a JSON body.
 */
export function downloadEndpoint(
  server: McpServer,
  ctx: Ctx,
  name: string,
  description: string,
  path: string,
  shape: Record<string, z.ZodTypeAny> = {},
  fileName = "document.pdf",
  method: "GET" | "POST" = "GET",
) {
  server.registerTool(
    name,
    { description, inputSchema: shape, annotations: annotationsFor("GET", { readOnly: true }) },
    async (args: Record<string, unknown>) => {
      try {
        const { path: filled, rest } = fillPath(path, args);
        const params = Object.fromEntries(Object.entries(rest).filter(([, v]) => v !== undefined));
        const file =
          method === "POST" ? await ctx.api.download(filled, undefined, { method: "POST", body: params }) : await ctx.api.download(filled, params);
        if (file.bytes > MAX_DOWNLOAD_BYTES) {
          return asError(
            new Error(`The file is ${(file.bytes / 1048576).toFixed(1)} MB, over the ${MAX_DOWNLOAD_BYTES / 1048576} MB limit. Narrow the date range or filters.`),
          );
        }
        const name = file.fileName || fileName;
        return {
          content: [
            {
              type: "resource" as const,
              resource: { uri: `truerp://files${filled}/${encodeURIComponent(name)}`, mimeType: file.mimeType, blob: file.base64 },
            },
            { type: "text" as const, text: `Downloaded ${name} (${file.mimeType}, ${Math.max(1, Math.round(file.bytes / 1024))} KB), attached as an embedded file.` },
          ],
        };
      } catch (err) {
        return asError(err);
      }
    },
  );
}

const zCsvData = z.string().optional().describe("The file content as plain text (CSV). Use this OR file_base64.");
const zFileBase64 = z.string().optional().describe("The file content, base64-encoded (Excel, ZIP, images, PDF). Use this OR csv_data.");
const zFileName = z.string().optional().describe("File name including extension, e.g. 'parties.csv' or 'stock.xlsx'");

const MIME_BY_EXT: Record<string, string> = {
  csv: "text/csv",
  txt: "text/plain",
  xlsx: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
  xls: "application/vnd.ms-excel",
  zip: "application/zip",
  pdf: "application/pdf",
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  webp: "image/webp",
};

/**
 * Register a tool backed by a multipart/form-data upload endpoint. The model
 * passes the file as csv_data (text) or file_base64; other args become form
 * fields.
 */
export function fileUploadEndpoint(
  server: McpServer,
  ctx: Ctx,
  name: string,
  description: string,
  path: string,
  shape: Record<string, z.ZodTypeAny> = {},
  opts: ToolOpts & { field?: string; defaultFileName?: string; method?: "POST" | "PUT" } = {},
) {
  const field = opts.field ?? "file";
  server.registerTool(
    name,
    {
      description,
      inputSchema: { ...shape, csv_data: zCsvData, file_base64: zFileBase64, file_name: zFileName },
      annotations: annotationsFor("POST", opts),
    },
    async (args: Record<string, unknown>) => {
      try {
        const { csv_data, file_base64, file_name, ...rest } = args as Record<string, unknown> & {
          csv_data?: string;
          file_base64?: string;
          file_name?: string;
        };
        const { path: filled, rest: fields } = fillPath(path, rest);
        // An "options" object is sent as individual form fields.
        if (fields.options && typeof fields.options === "object" && !Array.isArray(fields.options)) {
          Object.assign(fields, fields.options as Record<string, unknown>);
          delete fields.options;
        }
        let data: Buffer;
        if (typeof csv_data === "string" && csv_data.length > 0) {
          data = Buffer.from(csv_data, "utf-8");
        } else if (typeof file_base64 === "string" && file_base64.length > 0) {
          data = Buffer.from(file_base64.replace(/^data:[^,]*,/, ""), "base64");
        } else {
          throw new Error("Provide the file as csv_data (text) or file_base64");
        }
        if (data.length > MAX_UPLOAD_BYTES) throw new Error(`File is larger than ${MAX_UPLOAD_BYTES / 1048576} MB`);
        const fname = (file_name as string) || opts.defaultFileName || (csv_data ? "upload.csv" : "upload.bin");
        const ext = fname.split(".").pop()?.toLowerCase() ?? "";
        const result = await ctx.api.upload(
          filled,
          fields,
          [{ field, fileName: fname, mimeType: MIME_BY_EXT[ext] ?? "application/octet-stream", data }],
          opts.method ?? "POST",
        );
        return asResult(result ?? { ok: true });
      } catch (err) {
        return asError(err);
      }
    },
  );
}

/**
 * Register a settings-update tool that is safe for partial updates. Many
 * settings endpoints bind non-pointer fields, so an omitted field would be
 * reset to false/"" by a plain PUT. This reads the current settings, overlays
 * the fields the model provided, and PUTs the merged object (only keys in
 * shape are sent). Secret keys are never copied from the GET response (it
 * returns them masked); they are sent only when the model provides them.
 */
export function mergeUpdateEndpoint(
  server: McpServer,
  ctx: Ctx,
  name: string,
  description: string,
  getPath: string,
  putPath: string,
  shape: Record<string, z.ZodTypeAny>,
  opts: ToolOpts & { secretKeys?: string[]; method?: "PUT" | "PATCH" | "POST" } = {},
) {
  const secret = new Set(opts.secretKeys ?? []);
  server.registerTool(
    name,
    {
      description: `${description} Only the fields you pass are changed; everything else keeps its current value.`,
      inputSchema: shape,
      annotations: annotationsFor(opts.method ?? "PUT", opts),
    },
    async (args: Record<string, unknown>) => {
      try {
        const { path: filledPut, rest } = fillPath(putPath, args);
        const { path: filledGet } = fillPath(getPath, args);
        const current = await ctx.api.get(filledGet);
        let base: Record<string, unknown> = {};
        if (current && typeof current === "object" && !Array.isArray(current)) {
          base = current as Record<string, unknown>;
          for (const k of ["settings", "design", "data", "config", "integration"]) {
            const inner = base[k];
            if (inner && typeof inner === "object" && !Array.isArray(inner)) {
              base = inner as Record<string, unknown>;
              break;
            }
          }
        }
        const payload: Record<string, unknown> = {};
        const pathKeys = new Set([...putPath.matchAll(/:([A-Za-z0-9_-]+)/g)].map((m) => m[1].replace(/-/g, "_")));
        for (const key of Object.keys(shape)) {
          if (pathKeys.has(key)) continue;
          if (rest[key] !== undefined) payload[key] = rest[key];
          else if (!secret.has(key) && base[key] !== undefined && base[key] !== null) payload[key] = base[key];
        }
        const method = opts.method ?? "PUT";
        const data = await ctx.api.request(method, filledPut, { body: payload });
        return asResult(data ?? { ok: true });
      } catch (err) {
        return asError(err);
      }
    },
  );
}

/** Register a fully custom tool handler. */
export function custom(
  server: McpServer,
  name: string,
  description: string,
  shape: Record<string, z.ZodTypeAny>,
  handler: (args: Record<string, unknown>) => Promise<unknown>,
  opts: ToolOpts = {},
) {
  server.registerTool(
    name,
    {
      description,
      inputSchema: shape,
      annotations: annotationsFor("CUSTOM", { ...opts, readOnly: opts.readOnly ?? false, destructive: opts.destructive ?? false }),
    },
    async (args: Record<string, unknown>) => {
      try {
        return asResult(await handler(args));
      } catch (err) {
        return asError(err);
      }
    },
  );
}

// ---------- shared zod fragments ----------

export const zUuid = z.string().uuid().describe("UUID");
export const zDate = z
  .string()
  .describe(
    "RFC 3339 datetime (e.g. '2026-10-18T14:30:00+05:30' or '2026-10-18T00:00:00Z'). Bare 'YYYY-MM-DD' is only acceptable on list/date-range filters, not on create/update payloads.",
  );
export const zPage = z.number().int().min(1).optional().describe("Page number (default 1)");
export const zPerPage = z
  .number()
  .int()
  .min(1)
  .max(500)
  .optional()
  .describe(`Items per page (default ${DEFAULT_PAGE_SIZE || "all"}). Responses include the total count.`);
export const zSearch = z.string().optional().describe("Free-text search");
export const zFromTo = {
  from: zDate.optional().describe("Start date filter (YYYY-MM-DD)"),
  to: zDate.optional().describe("End date filter (YYYY-MM-DD)"),
};
export const zFromToDate = {
  from_date: zDate.optional().describe("Start date filter (YYYY-MM-DD)"),
  to_date: zDate.optional().describe("End date filter (YYYY-MM-DD)"),
};

/** A labelled charge/discount line, e.g. [{"label":"Freight","amount":50}] */
export const zAdditionalChargeItems = z
  .array(z.object({ label: z.string(), amount: z.number() }).passthrough())
  .optional()
  .describe("Labelled additional charges, e.g. [{label:'Freight',amount:50}]");

export const zPaymentMode = z
  .string()
  .optional()
  .describe("Payment mode: cash, upi, bank_transfer, cheque, card, credit, initial_investment");

export const zPaymentSplits = z
  .array(
    z
      .object({
        mode: z.string().describe("cash, upi, bank_transfer, cheque, card"),
        amount: z.number(),
        bank_account_id: zUuid.optional(),
      })
      .passthrough(),
  )
  .optional()
  .describe("Tender split — list of {mode, amount, bank_account_id?}");

export const zLineItem = z
  .object({
    product_id: zUuid.optional(),
    description: z.string().describe("Line description / item name"),
    quantity: z.number().default(1),
    unit: z.string().optional(),
    unit_price: z.number().default(0),
    discount: z.number().optional().describe("Line discount amount"),
    tax_rate: z.number().optional().describe("Tax % applied to the line"),
    hsn_code: z.string().optional(),
    sac_code: z.string().optional(),
    batch_no: z.string().optional(),
    exp_date: zDate.optional(),
  })
  .passthrough();
