import { z } from "zod";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { endpoint, custom, zUuid, type Ctx } from "./helpers.js";

export function registerOAuthTools(server: McpServer, ctx: Ctx) {
  endpoint(
    server,
    ctx,
    "list_oauth_clients",
    "List registered OAuth 2.0 client applications (super admin).",
    "GET",
    "/api/v1/oauth/clients",
  );
  endpoint(
    server,
    ctx,
    "create_oauth_client",
    "Register an OAuth 2.0 client (super admin). For a service agent (client_credentials) bind it to a dedicated, least-privilege user with user_id. The client_secret is returned once.",
    "POST",
    "/api/v1/oauth/clients",
    {
      client_name: z.string(),
      redirect_uris: z.string().optional().describe("Comma-separated redirect URIs (required for authorization_code)"),
      client_id: z.string().optional(),
      grant_types: z.string().optional().describe("Comma list of authorization_code, refresh_token, client_credentials, password (default authorization_code,refresh_token)"),
      scopes: z.string().optional().describe("Space list of read, write, admin, erp (default 'read write')"),
      is_public: z.boolean().optional().describe("Public client (PKCE, no secret)"),
      user_id: zUuid.optional().describe("User the client acts as for client_credentials"),
      store_id: zUuid.optional().describe("Store to scope client_credentials tokens to"),
    },
  );
  endpoint(
    server,
    ctx,
    "update_oauth_client",
    "Update an OAuth client (super admin): name, redirect URIs, grants, scopes, or the user/store it acts as (\"\" unbinds).",
    "PATCH",
    "/api/v1/oauth/clients/:id",
    {
      id: z.string().describe("Client UUID or client_id"),
      client_name: z.string().optional(),
      redirect_uris: z.string().optional(),
      grant_types: z.string().optional(),
      scopes: z.string().optional(),
      user_id: z.string().optional(),
      store_id: z.string().optional(),
    },
  );
  endpoint(
    server,
    ctx,
    "rotate_oauth_client_secret",
    "Issue a new secret for a confidential OAuth client (super admin). The old secret stops working immediately; the new one is shown once.",
    "POST",
    "/api/v1/oauth/clients/:id/rotate-secret",
    { id: z.string().describe("Client UUID or client_id") },
    { destructive: true },
  );
  endpoint(
    server,
    ctx,
    "delete_oauth_client",
    "Delete an OAuth 2.0 client application (super admin).",
    "DELETE",
    "/api/v1/oauth/clients/:id",
    { id: z.string() },
    { destructive: true },
  );
  endpoint(
    server,
    ctx,
    "get_oauth_userinfo",
    "Get authenticated OpenID/OAuth 2.0 user profile claims.",
    "GET",
    "/api/v1/oauth/userinfo",
  );
  endpoint(
    server,
    ctx,
    "revoke_oauth_token",
    "Revoke an OAuth 2.0 access or refresh token.",
    "POST",
    "/api/v1/oauth/revoke",
    { token: z.string() },
  );

  custom(
    server,
    "get_oauth_server_metadata",
    "Get RFC 8414 OAuth 2.0 Authorization Server Metadata and discovery endpoints.",
    {},
    async () => {
      const data = await ctx.api.get("/.well-known/oauth-authorization-server");
      return data;
    },
    { readOnly: true },
  );
}
