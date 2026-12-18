# Connecting TruERP to ChatGPT (summary)

The complete, current guide — ChatGPT, Claude, Gemini and Goosebot — is
**`docs/TruERP-MCP-Integration-Guide.pdf`** (regenerate with `python3 docs/make_mcp_guide.py docs/TruERP-MCP-Integration-Guide.pdf`).
The MCP server is built into the backend: see `backend/mcp/README.md`.
(`CHATGPT_SETUP_GUIDE.pdf` in this folder describes the old SSE/seeded-secret setup and is superseded.)

1. Deploy the TruERP backend behind HTTPS (set `OAUTH_MCP_CLIENT_SECRET` and `MCP_PUBLIC_URL=https://api.example.com`,
   keep `OAUTH_DCR_ENABLED=true`). It serves the MCP server at `/mcp`; turn proxy buffering off for `/mcp` and `/sse`.
2. ChatGPT → Settings → Apps & Connectors → Advanced → enable **Developer mode** → **Create** connector:
   - URL: `https://api.example.com/mcp?toolsets=essentials`
   - Authentication: **OAuth** (ChatGPT discovers and registers itself automatically)
3. Sign in on the TruERP consent page, choose permissions, and start a chat with the connector enabled.

Do not use the default `truerp-mcp-secret` in production.
