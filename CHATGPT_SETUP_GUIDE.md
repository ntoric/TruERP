# Connecting TruERP to ChatGPT (summary)

The complete, current guide — ChatGPT, Claude, Gemini and Goosebot — is
**`docs/TruERP-MCP-Integration-Guide.pdf`**. Server reference: `mcp-server/README.md`.
(`CHATGPT_SETUP_GUIDE.pdf` in this folder describes the old SSE/seeded-secret setup and is superseded.)

1. Deploy the TruERP backend (set `OAUTH_MCP_CLIENT_SECRET`, keep `OAUTH_DCR_ENABLED=true`).
2. Run the MCP server with `TRUERP_API_URL=<backend>` and `MCP_PUBLIC_URL=https://mcp.example.com`
   (`node dist/index.js --transport http` or the Dockerfile) behind HTTPS.
3. ChatGPT → Settings → Apps & Connectors → Advanced → enable **Developer mode** → **Create** connector:
   - URL: `https://mcp.example.com/mcp?toolsets=essentials`
   - Authentication: **OAuth** (ChatGPT discovers and registers itself automatically)
4. Sign in on the TruERP consent page, choose permissions, and start a chat with the connector enabled.

Do not use the default `truerp-mcp-secret` in production, and never set `MCP_ALLOW_ANONYMOUS=true` on a public server.
