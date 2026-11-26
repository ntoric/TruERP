# TruERP MCP Server

Model Context Protocol server that exposes the TruERP billing/ERP API as **723 tools** in 26 toolsets, for ChatGPT, Claude, Gemini, Cursor and your own agents (e.g. Goosebot).

- **Transports:** stdio (local clients) · **Streamable HTTP at `/mcp`** (current MCP spec) · legacy HTTP+SSE at `/sse`
- **Auth:** OAuth 2.1 per the MCP authorization spec — protected-resource metadata (RFC 9728), authorization-server metadata (RFC 8414), dynamic client registration (RFC 7591), PKCE S256, refresh rotation, scoped 1-hour tokens. Client credentials for service agents.
- **Per-connection tool selection:** `…/mcp?toolsets=essentials`, `?readonly=true`, `?include=` / `?exclude=`
- **ChatGPT deep research / company knowledge:** `search` and `fetch` tools

The full connection guide for ChatGPT, Claude, Gemini and Goosebot is `docs/TruERP-MCP-Integration-Guide.pdf` in the repository root.

## Quick start

```bash
cd mcp-server
npm ci && npm run build
npm test                                   # 25 integration checks against a fake local backend

# local stdio (Claude Desktop / Cursor / Gemini CLI start it themselves)
TRUERP_API_URL=http://localhost:8088 TRUERP_EMAIL=you@example.com TRUERP_PASSWORD=… node dist/index.js

# remote HTTP server
TRUERP_API_URL=http://localhost:8088 MCP_PUBLIC_URL=https://mcp.example.com node dist/index.js --transport http --port 8089

node dist/index.js --list-tools            # catalog (R = read-only, W = writes, D = destructive)
```

Docker: `docker build -t truerp-mcp-server . && docker run --env-file .env -p 8089:8089 truerp-mcp-server` (see `.env.example`, `docker-compose.example.yml`).

## Endpoints (HTTP mode)

| Path | Purpose |
|---|---|
| `POST/GET/DELETE /mcp` | Streamable HTTP MCP endpoint (use this) |
| `GET /sse`, `POST /messages` | Legacy HTTP+SSE |
| `GET /.well-known/oauth-protected-resource[/mcp]` | RFC 9728 metadata (clients find the auth server here) |
| `GET /.well-known/oauth-authorization-server` | RFC 8414 metadata |
| `/oauth/authorize`, `/oauth/token`, `/oauth/register`, `/oauth/revoke`, `/oauth/userinfo` | Proxied to the backend, so only this origin must be public |
| `GET /health`, `GET /ready` | Liveness; readiness (also checks the backend) |
| `GET /openapi.json` | Schema for ChatGPT *Custom GPT Actions* (secondary option) |

Staff chat connections also send `X-Chat-Identity` (see below).

Every `/mcp` and `/sse` request needs `Authorization: Bearer <token>`; without one the server answers `401` with `WWW-Authenticate: Bearer resource_metadata="…"`, which starts the OAuth flow in ChatGPT, Claude and Gemini CLI. Sessions are bound to the user who opened them.

## Connection options

| Query parameter | Example | Effect |
|---|---|---|
| `toolsets` | `?toolsets=essentials,gst` | Only these toolsets/presets (default: all) |
| `readonly` | `?readonly=true` | Hide every tool that can change data |
| `include` / `exclude` | `?exclude=delete_invoice` | Add/remove individual tools |
| `store_id` | `?store_id=<uuid>` | Store for super admins (same as `X-Store-ID`) |

Toolsets: `search, core, parties, products, inventory, purchase, sales, money, cashbank, reports, hr, accounting, misc, marketing, developer, audit, admin_notifications, support_portal, printer_docs, migration, user_mgmt, oauth, b2b_shop, compliance, notifications, settings`. Preset `essentials` = 55 everyday tools — recommended for ChatGPT, Claude and Gemini.

## OAuth scopes

| Scope | Allows |
|---|---|
| `read` | GET endpoints plus read-only computations (HSN search, GST calculator, stock check) |
| `write` | read + creating/changing records |
| `admin` | write + super-admin endpoints (stores, OAuth clients, importers, backups). Unticked by default on the consent page |
| `erp` | legacy alias of read + write |
| `customer` | agent clients only: exchange a verified identity for one customer's portal token |
| `staff_chat` | agent clients only: act as the staff member who linked the chat |

## Environment

| Variable | Default | Notes |
|---|---|---|
| `TRUERP_API_URL` | `http://localhost:8088` | Backend URL |
| `MCP_TRANSPORT` / `--transport` | `stdio` | `stdio` or `http` (`sse` accepted) |
| `MCP_PORT`, `MCP_HOST` | `8089`, `0.0.0.0` | |
| `MCP_PUBLIC_URL` | from Host / X-Forwarded-* | Set in production (exact https origin) |
| `MCP_TOOLSETS`, `MCP_READ_ONLY`, `MCP_INCLUDE_TOOLS`, `MCP_EXCLUDE_TOOLS` | all | Server defaults; connections may narrow, not widen, read-only |
| `MCP_DEFAULT_PAGE_SIZE` | `25` | Injected into list tools when the model omits page/per_page |
| `MCP_STATELESS` | `false` | No sessions; any replica serves any request |
| `MCP_SESSION_TTL_MINUTES`, `MCP_MAX_SESSIONS` | `30`, `1000` | |
| `MCP_CORS_ORIGINS` | `*` | Browser clients only; ChatGPT/Claude call server-to-server |
| `MCP_MAX_RESULT_CHARS`, `MCP_MAX_DOWNLOAD_MB`, `MCP_MAX_UPLOAD_MB` | `60000`, `10`, `20` | |
| `TRUERP_APP_URL` | — | Frontend base for links returned by `search`/`fetch` |
| `TRUERP_PUBLIC_API_URL` | — | Backend public URL written into `/openapi.json` |
| `MCP_ALLOW_ANONYMOUS` | `false` | Dev only: token-less requests use the server credentials below |
| `TRUERP_EMAIL`, `TRUERP_PASSWORD`, `TRUERP_TOTP_CODE` | — | stdio login (password grant) |
| `TRUERP_OAUTH_TOKEN`, `TRUERP_OAUTH_REFRESH_TOKEN` | — | stdio pre-issued tokens |
| `TRUERP_OAUTH_CLIENT_ID`, `TRUERP_OAUTH_CLIENT_SECRET`, `TRUERP_OAUTH_SCOPES` | — | stdio client credentials (client must be bound to a user) |
| `TRUERP_STORE_ID` | — | stdio `X-Store-ID` |

Backend variables: `OAUTH_MCP_CLIENT_SECRET` (rotates the seeded `truerp-mcp-client` secret — set it in production), `OAUTH_DCR_ENABLED` (default `true`), `OAUTH_ISSUER_URL`.

## Service agents (client credentials)

`client_credentials` is only issued to confidential clients **bound to a user**. Create a least-privilege user, then:

```bash
curl -X POST https://api.example.com/api/v1/oauth/clients -H "Authorization: Bearer <super-admin token>" \
  -H "Content-Type: application/json" \
  -d '{"client_id":"goosebot","client_name":"Goosebot","grant_types":"client_credentials","scopes":"read","user_id":"<service-user-uuid>"}'
# → {"client_id":"goosebot","client_secret":"…"}   (shown once; rotate with POST /api/v1/oauth/clients/goosebot/rotate-secret)
```

## Customer-facing bots (WhatsApp / Telegram)

The opt-in `customer` toolset (`…/mcp?toolsets=customer`, never part of "all") lets a bot act for **one verified customer**. Its tools are `my_account`, `my_invoices`, `my_invoice`, `my_invoice_pdf`, `my_payments`, `my_loyalty`, `my_statements`, `my_statement_pdf`, `my_support_tickets` and `create_my_support_ticket`.

1. Create a client with `"scopes":"customer"` and `"grant_types":"client_credentials"`, bound to a service user and store. The backend refuses to mix `customer` with other scopes, and a `customer` token cannot call any staff endpoint.
2. Each tool takes `customer_identity`, which the agent platform pins from the channel's verified identity: `phone:+91…` (WhatsApp sender, or a Telegram contact the user shared about themselves) and/or `telegram:<user id>` (a customer who linked through the store's Telegram bot). Goosebot: pin `{{contact.verified_identity}}`.
3. The server calls `POST /api/v1/oauth/customer-token` to swap the agent token and identity for a 15-minute portal token for that one party (cached). It then calls `/api/v1/portal/*`, which filters every query by that party.

No match or several matches → `CUSTOMER_NOT_IDENTIFIED`; the bot should offer the Telegram share-phone button or a human.

## Staff chat (owners, managers, staff on WhatsApp / Telegram)

A staff bot acts as **the staff member who linked the chat**, with that user's own role, store and permissions. A phone number alone never opens a staff account.

1. Create a client with `"scopes":"staff_chat"` and `"grant_types":"client_credentials"`, bound to a service user and store. Its token can't call any staff endpoint by itself.
2. The agent platform sends the chat's verified identity on every request in the **`X-Chat-Identity`** header (`telegram:<id>` and/or `phone:+91…`). Goosebot: add the header `X-Chat-Identity` = `{{contact.verified_identity}}` on the MCP server.
3. Each staff member links their chat once. They open **TruERP → user menu → Chat access**, choose *View only*, *View and make changes* or (super admins) *Full admin*, and send `link ABCD-EFGH` to the bot. The `link_my_chat` tool redeems the code, which is single-use and expires in 10 minutes.
4. For every request the server exchanges the agent token plus the identity for a 15-minute token for that user (`POST /api/v1/oauth/staff-token`). Tools then run exactly as if that user were signed in, so role checks, store scoping and the audit log all apply.

On these connections the `link_my_chat`, `unlink_my_chat` and `my_chat_access` tools are always added. An unlinked chat gets `STAFF_NOT_LINKED` from every other tool; a channel without a verified identity gets `STAFF_NOT_IDENTIFIED`. Sessions are bound to the chat, so one chat can never use another's session. Deactivating the user cuts access immediately. Unlinking (from the chat, or in Chat access, where owners can also see and remove everyone's links) takes effect within 15 minutes.

## Development

`src/index.ts` CLI · `src/server-http.ts` HTTP transports & OAuth proxy · `src/registry.ts` toolsets, filters, `$ref`-free schema cache · `src/client.ts` backend client · `src/tools/*.ts` one file per toolset (`helpers.ts`: `endpoint`, `downloadEndpoint`, `fileUploadEndpoint`, `mergeUpdateEndpoint`, `custom`).
