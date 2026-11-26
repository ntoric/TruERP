import json, sys, datetime
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.lib import colors
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.enums import TA_LEFT, TA_CENTER
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, PageTemplate, Frame, Paragraph, Spacer, Table, TableStyle,
                                PageBreak, Preformatted, KeepTogether, NextPageTemplate, CondPageBreak)
from reportlab.platypus.tableofcontents import TableOfContents
from reportlab.graphics.shapes import Drawing, Rect, String, Line, Polygon

OUT, CATALOG = sys.argv[1], sys.argv[2]
cat = json.load(open(CATALOG))
cat["essentials"] = [t["name"] for t in json.load(open(sys.argv[3]))["tools"]]

SUP = "/System/Library/Fonts/Supplemental/"
pdfmetrics.registerFont(TTFont("Body", SUP + "Arial.ttf"))
pdfmetrics.registerFont(TTFont("Body-Bold", SUP + "Arial Bold.ttf"))
pdfmetrics.registerFont(TTFont("Body-Italic", SUP + "Arial Italic.ttf"))
pdfmetrics.registerFont(TTFont("Mono", SUP + "Courier New.ttf"))
pdfmetrics.registerFont(TTFont("Mono-Bold", SUP + "Courier New Bold.ttf"))
from reportlab.pdfbase.pdfmetrics import registerFontFamily
registerFontFamily("Body", normal="Body", bold="Body-Bold", italic="Body-Italic", boldItalic="Body-Bold")
registerFontFamily("Mono", normal="Mono", bold="Mono-Bold", italic="Mono", boldItalic="Mono-Bold")

INK = colors.HexColor("#1f2433")
MUTED = colors.HexColor("#5b6275")
ACCENT = colors.HexColor("#4f46e5")
ACCENT_SOFT = colors.HexColor("#eef0ff")
CODE_BG = colors.HexColor("#f4f5f8")
RULE = colors.HexColor("#d9dce4")
WARN_BG = colors.HexColor("#fff6e5")
WARN = colors.HexColor("#b26a00")
OK_BG = colors.HexColor("#ebf7ef")

st = {
    "body": ParagraphStyle("body", fontName="Body", fontSize=9.6, leading=14, textColor=INK, spaceAfter=5),
    "small": ParagraphStyle("small", fontName="Body", fontSize=8.2, leading=11, textColor=MUTED),
    "cell": ParagraphStyle("cell", fontName="Body", fontSize=8.4, leading=11, textColor=INK),
    "cellb": ParagraphStyle("cellb", fontName="Body-Bold", fontSize=8.4, leading=11, textColor=INK),
    "h1": ParagraphStyle("h1", fontName="Body-Bold", fontSize=19, leading=24, textColor=INK, spaceBefore=4, spaceAfter=10),
    "h2": ParagraphStyle("h2", fontName="Body-Bold", fontSize=13, leading=17, textColor=INK, spaceBefore=12, spaceAfter=6),
    "h3": ParagraphStyle("h3", fontName="Body-Bold", fontSize=10.5, leading=14, textColor=ACCENT, spaceBefore=8, spaceAfter=4),
    "bullet": ParagraphStyle("bullet", fontName="Body", fontSize=9.6, leading=14, textColor=INK, leftIndent=14, bulletIndent=3, spaceAfter=2),
    "step": ParagraphStyle("step", fontName="Body", fontSize=9.6, leading=14, textColor=INK, leftIndent=18, bulletIndent=2, spaceAfter=3),
    "code": ParagraphStyle("code", fontName="Mono", fontSize=7.9, leading=10.2, textColor=INK),
    "toc1": ParagraphStyle("toc1", fontName="Body-Bold", fontSize=10, leading=16, leftIndent=0),
    "toc2": ParagraphStyle("toc2", fontName="Body", fontSize=9, leading=13, leftIndent=14, textColor=MUTED),
    "cat": ParagraphStyle("cat", fontName="Mono", fontSize=6.6, leading=8.4, textColor=INK),
}

class Doc(BaseDocTemplate):
    def afterFlowable(self, f):
        if isinstance(f, Paragraph) and f.style.name in ("h1", "h2"):
            level = 0 if f.style.name == "h1" else 1
            text = f.getPlainText()
            key = "h%d-%d" % (level, id(f))
            self.canv.bookmarkPage(key)
            self.canv.addOutlineEntry(text, key, level=level, closed=level > 0)
            self.notify("TOCEntry", (level, text, self.page, key))

W, H = A4
M = 18 * mm
doc = Doc(OUT, pagesize=A4, leftMargin=M, rightMargin=M, topMargin=20 * mm, bottomMargin=18 * mm,
          title="TruERP MCP Integration Guide", author="TruERP", subject="Connecting TruERP to ChatGPT, Claude, Gemini and Goosebot")
frame = Frame(M, 18 * mm, W - 2 * M, H - 38 * mm, id="f")
TODAY = "26 November 2026"

def deco(c, d):
    c.saveState()
    c.setStrokeColor(RULE); c.setLineWidth(0.5)
    c.line(M, H - 14 * mm, W - M, H - 14 * mm)
    c.setFont("Body", 7.5); c.setFillColor(MUTED)
    c.drawString(M, H - 12 * mm, "TruERP MCP Integration Guide")
    c.drawRightString(W - M, H - 12 * mm, "MCP server 2.0.0")
    c.line(M, 13 * mm, W - M, 13 * mm)
    c.drawString(M, 9 * mm, TODAY)
    c.drawRightString(W - M, 9 * mm, "Page %d" % d.page)
    c.restoreState()

def cover(c, d):
    c.saveState()
    c.setFillColor(INK); c.rect(0, 0, W, H, fill=1, stroke=0)
    c.setFillColor(ACCENT); c.rect(0, H * 0.58, W, 5, fill=1, stroke=0)
    c.setFillColor(colors.white)
    c.setFont("Body-Bold", 34); c.drawString(M, H * 0.66, "TruERP MCP")
    c.setFont("Body-Bold", 34); c.drawString(M, H * 0.66 - 42, "Integration Guide")
    c.setFont("Body", 13); c.setFillColor(colors.HexColor("#c7cbe0"))
    c.drawString(M, H * 0.52, "Deploy the TruERP MCP server and connect it to ChatGPT,")
    c.drawString(M, H * 0.52 - 18, "Claude, Gemini and the Goosebot agent platform")
    c.setFont("Body", 9.5)
    y = 42 * mm
    for line in ["MCP server 2.0.0  ·  736 tools in 28 toolsets",
                 "Transports: Streamable HTTP (/mcp), HTTP+SSE (/sse), stdio",
                 "Authorization: OAuth 2.1 with PKCE, dynamic client registration, scoped tokens",
                 TODAY]:
        c.drawString(M, y, line); y -= 14
    c.restoreState()

doc.addPageTemplates([PageTemplate(id="cover", frames=[frame], onPage=cover),
                      PageTemplate(id="body", frames=[frame], onPage=deco)])

story = []
P = lambda t, s="body": Paragraph(t, st[s])
def H1(t): story.append(CondPageBreak(95 * mm)); story.append(P(t, "h1"))
def H2(t): story.append(CondPageBreak(55 * mm)); story.append(P(t, "h2"))
def H3(t): story.append(CondPageBreak(25 * mm)); story.append(P(t, "h3"))
def T(t): story.append(P(t))
def B(items):
    for i in items: story.append(Paragraph(i, st["bullet"], bulletText="•"))
    story.append(Spacer(1, 3))
def STEPS(items):
    for n, i in enumerate(items, 1): story.append(Paragraph(i, st["step"], bulletText="%d." % n))
    story.append(Spacer(1, 3))
def CODE(text, title=None):
    pre = Preformatted(text.strip("\n"), st["code"])
    rows = [[pre]]
    t = Table(rows, colWidths=[W - 2 * M])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), CODE_BG), ("BOX", (0, 0), (-1, -1), 0.4, RULE),
                           ("LEFTPADDING", (0, 0), (-1, -1), 7), ("RIGHTPADDING", (0, 0), (-1, -1), 7),
                           ("TOPPADDING", (0, 0), (-1, -1), 5), ("BOTTOMPADDING", (0, 0), (-1, -1), 5)]))
    story.append(t); story.append(Spacer(1, 6))
def NOTE(text, kind="info"):
    bg, edge = {"info": (ACCENT_SOFT, ACCENT), "warn": (WARN_BG, WARN), "ok": (OK_BG, colors.HexColor("#2f8f4e"))}[kind]
    t = Table([[P(text, "cell")]], colWidths=[W - 2 * M])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), bg), ("LINEBEFORE", (0, 0), (0, -1), 2.5, edge),
                           ("LEFTPADDING", (0, 0), (-1, -1), 8), ("TOPPADDING", (0, 0), (-1, -1), 5), ("BOTTOMPADDING", (0, 0), (-1, -1), 6)]))
    story.append(t); story.append(Spacer(1, 7))
def TABLE(header, rows, widths, mono_cols=()):
    total = W - 2 * M
    cw = [total * w for w in widths]
    def cell(v, i, head=False):
        if head: return P(v, "cellb")
        if i in mono_cols: return Paragraph('<font name="Mono" size="7.8">%s</font>' % v, st["cell"])
        return P(v, "cell")
    data = [[cell(h, i, True) for i, h in enumerate(header)]] + [[cell(v, i) for i, v in enumerate(r)] for r in rows]
    t = Table(data, colWidths=cw, repeatRows=1)
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, 0), ACCENT_SOFT), ("LINEBELOW", (0, 0), (-1, 0), 0.6, ACCENT),
                           ("LINEBELOW", (0, 1), (-1, -1), 0.3, RULE), ("VALIGN", (0, 0), (-1, -1), "TOP"),
                           ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 4)]))
    story.append(t); story.append(Spacer(1, 8))
def code(s): return '<font name="Mono" size="8.6">%s</font>' % s

def arch_diagram():
    dw, dh = W - 2 * M, 190
    d = Drawing(dw, dh)
    def box(x, y, w, h, title, sub, fill):
        d.add(Rect(x, y, w, h, rx=6, ry=6, fillColor=fill, strokeColor=RULE, strokeWidth=0.8))
        d.add(String(x + w / 2, y + h - 16, title, fontName="Body-Bold", fontSize=9, textAnchor="middle", fillColor=INK))
        for i, s in enumerate(sub):
            d.add(String(x + w / 2, y + h - 30 - i * 11, s, fontName="Body", fontSize=7.4, textAnchor="middle", fillColor=MUTED))
    def arrow(x1, y1, x2, y2, label=None, ly=0):
        d.add(Line(x1, y1, x2, y2, strokeColor=ACCENT, strokeWidth=1.1))
        import math
        a = math.atan2(y2 - y1, x2 - x1); L = 6
        d.add(Polygon([x2, y2, x2 - L * math.cos(a - 0.4), y2 - L * math.sin(a - 0.4), x2 - L * math.cos(a + 0.4), y2 - L * math.sin(a + 0.4)], fillColor=ACCENT, strokeColor=ACCENT))
        if label:
            d.add(String((x1 + x2) / 2, (y1 + y2) / 2 + 5 + ly, label, fontName="Body", fontSize=7, textAnchor="middle", fillColor=ACCENT))
    bw = 104
    box(0, 120, bw, 62, "AI clients", ["ChatGPT · Claude", "Gemini CLI · Cursor", "Goosebot agents"], colors.white)
    box(dw / 2 - 72, 112, 144, 78, "TruERP MCP server", ["Node · port 8089", "/mcp  (Streamable HTTP)", "/sse  (legacy)", "/oauth/*  ·  /.well-known/*"], ACCENT_SOFT)
    box(dw - bw, 120, bw, 62, "TruERP backend", ["Go · port 8088", "REST API /api/v1", "OAuth 2.0 provider"], colors.white)
    box(dw / 2 - 72, 6, 144, 58, "User's browser", ["TruERP sign-in &", "consent page (once)"], colors.white)
    arrow(bw, 160, dw / 2 - 72, 160, "MCP + Bearer token")
    arrow(dw / 2 - 72, 140, bw, 140, "tool results", -16)
    arrow(dw / 2 + 72, 160, dw - bw, 160, "REST, caller's token")
    arrow(dw / 2 + 72, 140, dw - bw, 140, "OAuth proxy", -16)
    arrow(dw / 2, 64, dw / 2, 112)
    d.add(String(dw / 2 + 6, 86, "authorize via /oauth/authorize", fontName="Body", fontSize=7, fillColor=ACCENT))
    return d

# ---------------------------------------------------------------- cover + toc
story.append(NextPageTemplate("body"))
story.append(PageBreak())
story.append(Paragraph("Contents", ParagraphStyle("tochead", parent=st["h1"])))
toc = TableOfContents(); toc.levelStyles = [st["toc1"], st["toc2"]]
story.append(toc)
story.append(PageBreak())

# ---------------------------------------------------------------- 1 overview
H1("1. Overview")
T("The <b>TruERP MCP server</b> lets AI assistants work with a TruERP business the way a staff member would: look up invoices, "
  "customers, stock and reports, and (when allowed) create invoices, payments, parties and more. It speaks the "
  "<b>Model Context Protocol (MCP)</b>, the open standard that ChatGPT, Claude, Gemini CLI, Cursor and the Goosebot agent platform "
  "use to call external tools.")
T("Each AI connection acts <b>as a real TruERP user</b>. The user signs in once on the TruERP consent page and chooses what the "
  "assistant may do (read only, or read and write). TruERP's normal permissions, store scoping and audit log apply to every call.")
story.append(arch_diagram()); story.append(Spacer(1, 6))
H2("1.1 What you get")
TABLE(["Capability", "Details"], [
    ["736 tools, 28 toolsets", "Sales, purchases, parties, products, inventory, payments, cash &amp; bank, reports, GST, HR, accounting, POS, B2B shop, marketing, settings and administration, plus customer self-service and staff chat linking for WhatsApp/Telegram bots. Appendix A lists every tool."],
    ["Curated essentials preset", "55 everyday tools (search, dashboard, invoices, parties, products, stock, payments, GST helpers). Recommended for ChatGPT, Claude and Gemini."],
    ["search / fetch", "The two-tool contract ChatGPT uses for deep research and company knowledge; also a quick entry point for any client."],
    ["Transports", "Streamable HTTP at <b>/mcp</b> (current MCP spec), legacy HTTP+SSE at <b>/sse</b>, and stdio for local clients."],
    ["Authorization", "OAuth 2.1 per the MCP authorization spec: protected-resource metadata (RFC 9728), server metadata (RFC 8414), dynamic client registration (RFC 7591), PKCE S256, rotating refresh tokens, 1-hour scoped access tokens. Client credentials for service agents."],
    ["Per-connection control", "Append <b>?toolsets=…</b>, <b>?readonly=true</b>, <b>?include=</b> / <b>?exclude=</b> or <b>?store_id=</b> to the connector URL."],
    ["Files", "Reports, invoices and statements download as PDF/Excel attachments; CSV/Excel imports and attachments upload from the chat."],
], [0.25, 0.75])
H2("1.2 Which connection method to use")
TABLE(["Client", "Method", "Authentication", "Section"], [
    ["ChatGPT (web/desktop)", "Custom MCP connector (developer mode)", "OAuth sign-in (automatic registration)", "4"],
    ["ChatGPT Custom GPT", "GPT Actions with /openapi.json (limited)", "OAuth, client entered manually", "4.5"],
    ["Claude (claude.ai, Desktop, mobile)", "Custom connector (remote MCP)", "OAuth sign-in (automatic registration)", "5"],
    ["Claude Code / Cursor / VS Code", "Remote HTTP server, or local stdio", "OAuth, or env credentials", "5.3, 7"],
    ["Gemini CLI", "httpUrl server in settings.json", "OAuth discovery", "6"],
    ["Gemini API / your own code", "Your agent's MCP client", "Bearer / client credentials", "6.3"],
    ["Goosebot (own agent platform)", "Settings &gt; MCP servers", "OAuth 2.0 client credentials", "8"],
    ["Customers on WhatsApp / Telegram", "Goosebot bot + customer toolset", "customer scope + verified identity", "9"],
    ["Owners, managers, staff on WhatsApp / Telegram", "Goosebot bot + X-Chat-Identity header", "staff_chat scope + one-time link code", "10"],
], [0.26, 0.31, 0.3, 0.13])

# ---------------------------------------------------------------- 2 deploy
H1("2. Deploying the MCP server")
H2("2.1 Requirements")
B(["A running TruERP backend (this release's OAuth changes included) and the TruERP database.",
   "Node.js 18+ (22 LTS recommended) or Docker.",
   "A public <b>HTTPS</b> hostname for the MCP server, e.g. <b>mcp.example.com</b>. ChatGPT and Claude only connect to public HTTPS URLs. The backend itself may stay private: the MCP server proxies the OAuth endpoints.",
   "A reverse proxy (nginx, Caddy, Traefik, a cloud load balancer) that does not buffer streamed responses."])
H2("2.2 Configure the backend")
T("Set these on the Go backend and restart it:")
TABLE(["Variable", "Value", "Why"], [
    ["OAUTH_MCP_CLIENT_SECRET", "a long random string", "Rotates the secret of the seeded <b>truerp-mcp-client</b> (used by local stdio logins). Never keep the development default in production."],
    ["OAUTH_DCR_ENABLED", "true (default)", "Lets ChatGPT, Claude and Gemini register themselves. Registered clients can only use the sign-in (authorization code) flow."],
    ["OAUTH_ISSUER_URL", "https://api.example.com (optional)", "Issuer printed in the backend's own metadata when it is reached directly."],
    ["JWT_SECRET", "a long random string", "Signs all tokens. Required in production."],
], [0.28, 0.25, 0.47], mono_cols=(0,))
H2("2.3 Run with Docker (recommended)")
CODE("""
cd mcp-server
cp .env.example .env           # then edit TRUERP_API_URL and MCP_PUBLIC_URL
docker build -t truerp-mcp-server:2.0.0 .
docker run -d --name truerp-mcp --restart unless-stopped \\
  --env-file .env -p 127.0.0.1:8089:8089 truerp-mcp-server:2.0.0
curl -s http://127.0.0.1:8089/health      # {"status":"ok","version":"2.0.0",...}
curl -s http://127.0.0.1:8089/ready       # also checks the backend
""")
T("Minimum <b>.env</b>:")
CODE("""
TRUERP_API_URL=http://truerp-backend:8088      # internal backend URL
MCP_PUBLIC_URL=https://mcp.example.com         # exact public origin, no trailing slash
TRUERP_APP_URL=https://app.example.com         # optional: links in search results
""")
H2("2.4 Run with Node")
CODE("""
cd mcp-server
npm ci && npm run build && npm test           # tests run against a local fake backend
TRUERP_API_URL=http://127.0.0.1:8088 MCP_PUBLIC_URL=https://mcp.example.com \\
  node dist/index.js --transport http --port 8089 --host 127.0.0.1
""")
T("Run it under a process manager (systemd, pm2) for restarts. The server shuts down gracefully on SIGTERM.")
H2("2.5 Reverse proxy (nginx)")
CODE("""
server {
  listen 443 ssl http2;
  server_name mcp.example.com;
  # ssl_certificate ... ; ssl_certificate_key ... ;

  location / {
    proxy_pass http://127.0.0.1:8089;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header X-Forwarded-Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_buffering off;              # required for /mcp and /sse streams
    proxy_cache off;
    proxy_read_timeout 1h;
    client_max_body_size 30m;         # file uploads from chat
  }
}
""")
NOTE("<b>Quick public test without a domain:</b> <font name='Mono'>cloudflared tunnel --url http://localhost:8089</font> prints an https://….trycloudflare.com URL. "
     "Set MCP_PUBLIC_URL to it and restart the MCP server. Use a fixed hostname for anything long-lived: connectors remember the URL.")
H2("2.6 Verify the deployment")
CODE("""
curl -s https://mcp.example.com/health
curl -s https://mcp.example.com/.well-known/oauth-protected-resource
curl -s https://mcp.example.com/.well-known/oauth-authorization-server
curl -si -X POST https://mcp.example.com/mcp \\
     -H 'Content-Type: application/json' -d '{}' | grep -i www-authenticate
# WWW-Authenticate: Bearer realm="truerp-mcp",
#   resource_metadata="https://mcp.example.com/.well-known/oauth-protected-resource", ...
""")
T("All URLs in the metadata must start with your public https origin. If they show http:// or an internal host, set "
  "<b>MCP_PUBLIC_URL</b> (or fix the proxy's X-Forwarded-* headers).")
H2("2.7 Scaling")
B(["One container handles many users; each connection is an MCP session held in memory (idle sessions close after 30 minutes).",
   "Several replicas: either enable sticky sessions on the <b>Mcp-Session-Id</b> header, or set <b>MCP_STATELESS=true</b> so any replica can serve any request (Streamable HTTP only).",
   "Clients reconnect automatically after a restart: an unknown session returns 404 and the client re-initializes."])

# ---------------------------------------------------------------- 3 security
H1("3. Security model")
H2("3.1 How a connection is authorized")
STEPS(["The AI client calls <b>/mcp</b> without a token and receives <b>401</b> with a <b>resource_metadata</b> link (RFC 9728).",
       "It reads the metadata, finds the authorization server (the MCP host itself) and registers as an OAuth client (RFC 7591).",
       "It opens the TruERP sign-in page in the user's browser. The user enters their TruERP e-mail, password and 2FA code, ticks the permissions to grant and clicks <b>Authorize</b>.",
       "The client exchanges the code (with PKCE) for a 1-hour access token and a refresh token, then calls tools with <b>Authorization: Bearer</b>.",
       "Every tool call reaches the TruERP API with that user's token; TruERP permissions, store scoping and the audit log apply."])
H2("3.2 Permissions (scopes)")
TABLE(["Scope", "Allows", "Consent page"], [
    ["read", "All GET endpoints plus read-only computations (HSN search, GST calculator, GSTIN validation, stock check, loyalty redemption preview).", "ticked"],
    ["write", "read + creating and changing records (invoices, payments, parties, stock, settings).", "ticked"],
    ["admin", "write + super-admin endpoints: stores, users, OAuth clients, importers, backups, compliance. Only takes effect if the user's own role allows it.", "<b>unticked</b> by default"],
    ["erp", "Legacy alias of read + write, kept for older clients.", "if requested"],
], [0.12, 0.66, 0.22], mono_cols=(0,))
NOTE("Store owners count as super admins in TruERP. Tools such as bulk importers (import_parties_csv, migration jobs) therefore need the <b>admin</b> box ticked. "
     "Without it they return <font name='Mono'>insufficient_scope</font> — the intended safe default.", "info")
H2("3.3 Protections built in")
B(["Redirect URIs must be registered; codes are single-use (a replayed code revokes the grant) and expire in 10 minutes; public clients must use PKCE S256.",
   "Refresh tokens are bound to their client and rotate on every use; access tokens last 1 hour.",
   "Client secrets are stored hashed and shown once. <b>client_credentials</b> is only issued to confidential clients bound to a specific user — never to an anonymous admin.",
   "The MCP server always requires a bearer token; an MCP session is bound to the user who opened it, and requests on it with another user's token get 403.",
   "Agent platforms get special scopes that open nothing on their own: <b>customer</b> (one verified customer's portal, chapter 9) and <b>staff_chat</b> (the staff member who linked the chat, chapter 10).",
   "Tool annotations (read-only, destructive, idempotent) let ChatGPT and Claude ask for confirmation before changes.",
   "The consent page cannot be framed (clickjacking) and sign-in attempts are rate-limited."])
H2("3.4 Recommendations")
B(["Connect assistants with the least privilege that works: <b>read</b> for analysis, <b>read + write</b> for staff who create documents.",
   "For shared or customer-facing agents, use a dedicated low-privilege TruERP user (see section 8).",
   "Prompt injection is real: content in invoices, notes or e-mails can try to steer an assistant. Keep destructive tools behind confirmation and prefer <b>?readonly=true</b> where writes are not needed.",
   "Never set <b>MCP_ALLOW_ANONYMOUS=true</b> on a reachable server; it lets token-less requests use the server's own credentials.",
   "Revoke access by deleting the client in TruERP (DELETE /api/v1/oauth/clients/&lt;id&gt;) or by removing the connector in the AI app."])

# ---------------------------------------------------------------- 4 ChatGPT
H1("4. Connecting ChatGPT")
T("ChatGPT connects to remote MCP servers as <b>custom connectors</b> (also called apps). Creating one requires a plan and workspace "
  "settings that allow developer mode / custom connectors; on Business, Enterprise and Edu workspaces an admin may need to enable it. "
  "Menu names below are those current at the time of writing and may move slightly between ChatGPT releases.")
H2("4.1 Create the connector")
STEPS(["Open <b>ChatGPT → Settings → Apps &amp; Connectors → Advanced settings</b> and turn on <b>Developer mode</b>.",
       "Back in <b>Apps &amp; Connectors</b>, click <b>Create</b> (or <b>Add custom connector</b>).",
       "Fill in: <b>Name</b> TruERP · <b>Description</b> “Billing, inventory and accounting for our business” · <b>MCP server URL</b> "
       + code("https://mcp.example.com/mcp?toolsets=essentials") + " · <b>Authentication</b> OAuth.",
       "Leave the OAuth client fields empty: ChatGPT registers itself automatically (dynamic client registration). Accept the custom-connector warning and click <b>Create</b>.",
       "ChatGPT opens the TruERP sign-in page. Sign in, keep <b>read</b> and <b>write</b> ticked (tick <b>admin</b> only if needed) and click <b>Authorize</b>.",
       "The connector shows as connected and lists its tools."])
NOTE("Start with <b>?toolsets=essentials</b> (55 tools). ChatGPT picks tools more reliably from a short list. Create a second connector, e.g. "
     "<font name='Mono'>…/mcp?toolsets=reports,gst</font>, for specialised work rather than exposing all 723 tools at once.")
H2("4.2 Use it in a chat")
STEPS(["Start a new chat, open the <b>+</b> / tools menu, choose <b>Developer mode</b> (or <b>More</b>) and enable the <b>TruERP</b> connector.",
       "Ask in plain language. ChatGPT chooses tools, shows each call, and asks for confirmation before tools that change data.",
       "Expand a tool call to see exactly what was sent to TruERP and what came back."])
TABLE(["Example request", "Tools typically used"], [
    ["“How were sales this month compared with last month?”", "get_periodic_report, get_dashboard_stats"],
    ["“Which customers owe us more than Rs 50,000?”", "get_party_balance_report, get_outstanding_report"],
    ["“Find invoice INV-0042 and tell me if it is paid.”", "search, fetch / get_invoice"],
    ["“Create an invoice for Ramesh Traders: 10 kg basmati rice at Rs 120.”", "search, list_products, create_invoice"],
    ["“Record Rs 15,000 received from Ramesh by UPI against his oldest bill.”", "list_invoices, create_payment_in"],
    ["“Which items are below reorder level?”", "get_low_stock_alerts, get_stock_balance"],
    ["“Send invoice INV-0042 to the customer on WhatsApp.”", "send_invoice_whatsapp"],
    ["“Give me this quarter's GST summary.”", "get_gst_summary"],
], [0.62, 0.38])
H2("4.3 Deep research and company knowledge")
T("The <b>search</b> and <b>fetch</b> tools follow the contract ChatGPT uses for deep research and company-knowledge connectors. "
  "<b>search</b> looks across invoices, purchase bills, parties and products and returns ids such as "
  + code("invoice:&lt;uuid&gt;") + "; <b>fetch</b> returns the full record. Set <b>TRUERP_APP_URL</b> so citations link to the TruERP web app. "
  "For deep research, a read-only connector is enough: " + code("…/mcp?toolsets=search&amp;readonly=true") + ".")
H2("4.4 Read-only connectors for analysts")
T("Add " + code("&amp;readonly=true") + " to the URL to hide every tool that can change data, and untick <b>write</b> on the consent page. "
  "The two controls are independent: the URL limits what the model sees, the scope limits what the token can do.")
H2("4.5 Alternative: Custom GPT Actions")
T("Custom GPTs cannot use MCP. A small REST schema for <b>GPT Actions</b> (dashboard, invoices, parties, products, low stock, payments, P&amp;L) is "
  "served at " + code("https://mcp.example.com/openapi.json") + " with the backend URL from <b>TRUERP_PUBLIC_API_URL</b>. It needs the backend to be public.")
STEPS(["Create an OAuth client in TruERP (super admin) with grant types authorization_code,refresh_token and a temporary redirect URI.",
       "In the GPT editor: <b>Configure → Actions → Create new action → Import from URL</b> → the /openapi.json URL.",
       "<b>Authentication → OAuth</b>: client id and secret from step 1, authorization URL "
       + code("https://api.example.com/api/v1/oauth/authorize") + ", token URL " + code("…/api/v1/oauth/token") + ", scope " + code("read write") + ".",
       "Copy the callback URL the GPT editor shows and set it as the client's redirect URI: "
       + code("PATCH /api/v1/oauth/clients/&lt;id&gt; {\"redirect_uris\": \"&lt;callback&gt;\"}") + "."])
NOTE("Prefer the MCP connector: it exposes far more tools, handles file downloads and needs no manual client setup.", "info")

# ---------------------------------------------------------------- 5 Claude
H1("5. Connecting Claude")
H2("5.1 claude.ai, Claude Desktop and mobile (custom connector)")
STEPS(["Open <b>Settings → Connectors</b> and choose <b>Add custom connector</b>. On Team and Enterprise plans an owner may need to add it under the organisation's connector settings first.",
       "Name: <b>TruERP</b>. Remote MCP server URL: " + code("https://mcp.example.com/mcp?toolsets=essentials") + ".",
       "Leave the advanced OAuth client id/secret empty (Claude registers itself), then click <b>Add</b> and <b>Connect</b>.",
       "Sign in on the TruERP page and authorize. The connector is then available in Claude on the web, desktop and mobile apps."])
T("In a chat, enable TruERP from the tools/connectors menu and ask your question. Claude asks for approval before tools that change data; "
  "you can set per-tool permissions in the connector's settings.")
H2("5.2 If you prefer a pre-created OAuth client")
T("Claude's advanced settings accept a client id and secret. Create one in TruERP with the Claude callback as redirect URI:")
CODE("""
curl -X POST https://api.example.com/api/v1/oauth/clients \\
  -H "Authorization: Bearer <super-admin token>" -H "Content-Type: application/json" \\
  -d '{"client_name": "Claude",
       "grant_types": "authorization_code,refresh_token",
       "scopes": "read write",
       "redirect_uris": "https://claude.ai/api/mcp/auth_callback,
                         https://claude.com/api/mcp/auth_callback"}'
# (redirect_uris is one comma-separated string; written on two lines here for print)
""")
H2("5.3 Claude Code")
CODE("""
claude mcp add --transport http truerp "https://mcp.example.com/mcp?toolsets=essentials"
# then inside Claude Code run /mcp, select truerp and choose Authenticate
""")
H2("5.4 Claude Desktop with a local server (stdio)")
T("For a single user on one computer you can also let Claude Desktop start the server locally. Edit "
  "<b>claude_desktop_config.json</b> (Settings → Developer → Edit Config):")
CODE("""
{
  "mcpServers": {
    "truerp": {
      "command": "node",
      "args": ["/absolute/path/to/billbook_clone/mcp-server/dist/index.js"],
      "env": {
        "TRUERP_API_URL": "https://api.example.com",
        "TRUERP_EMAIL": "you@example.com",
        "TRUERP_PASSWORD": "<password>",
        "MCP_TOOLSETS": "essentials"
      }
    }
  }
}
""")
NOTE("Local stdio stores the password in a file on that computer. Prefer the remote connector for anything shared.", "warn")

# ---------------------------------------------------------------- 6 Gemini
H1("6. Connecting Gemini")
H2("6.1 Gemini CLI")
T("Add the server to <b>~/.gemini/settings.json</b> (or the project's <b>.gemini/settings.json</b>):")
CODE("""
{
  "mcpServers": {
    "truerp": {
      "httpUrl": "https://mcp.example.com/mcp?toolsets=essentials",
      "timeout": 60000
    }
  }
}
""")
T("Start <b>gemini</b> and run " + code("/mcp auth truerp") + ". The CLI discovers the OAuth server, registers, and opens the TruERP sign-in page. "
  + code("/mcp") + " then lists the connected tools. TruERP's tool schemas contain no <i>$ref</i> pointers, which Gemini's function calling rejects.")
H2("6.2 Gemini CLI with a local server")
CODE("""
{
  "mcpServers": {
    "truerp": {
      "command": "node",
      "args": ["/absolute/path/to/mcp-server/dist/index.js"],
      "env": { "TRUERP_API_URL": "https://api.example.com", "TRUERP_EMAIL": "you@example.com",
               "TRUERP_PASSWORD": "<password>", "MCP_TOOLSETS": "essentials" }
    }
  }
}
""")
H2("6.3 Gemini in your own application")
T("The Gemini API does not connect to MCP servers by itself: your application runs an MCP client (the official SDKs and the Google "
  "Gen AI SDK provide one) or uses Goosebot, which already supports Gemini models with MCP tools (section 8). Authenticate with a "
  "client-credentials client bound to a service user, as in section 8.1.")

# ---------------------------------------------------------------- 7 other clients
H1("7. Other MCP clients")
TABLE(["Client", "Configuration"], [
    ["Cursor", "Settings → MCP → Add server, or .cursor/mcp.json: {\"mcpServers\":{\"truerp\":{\"url\":\"https://mcp.example.com/mcp?toolsets=essentials\"}}} — sign in when prompted."],
    ["VS Code (Copilot agent mode)", ".vscode/mcp.json: {\"servers\":{\"truerp\":{\"type\":\"http\",\"url\":\"https://mcp.example.com/mcp\"}}}"],
    ["MCP Inspector (testing)", "npx @modelcontextprotocol/inspector → transport Streamable HTTP → URL …/mcp → Open Auth Settings → Quick OAuth Flow."],
    ["Any SDK client", "Streamable HTTP at /mcp with Authorization: Bearer &lt;token&gt;; legacy clients may use /sse (+ POST /messages?sessionId=…)."],
], [0.25, 0.75])

# ---------------------------------------------------------------- 8 Goosebot
H1("8. Connecting the Goosebot agent platform")
T("Goosebot (the chatbot builder) connects to remote MCP servers from <b>Settings → MCP servers</b> and lets each bot switch on "
  "selected tools. It runs as a service, so it uses the <b>OAuth 2.0 client credentials</b> grant with a client bound to a dedicated TruERP user. "
  "This setup was verified end to end with Goosebot's own MCP client over both Streamable HTTP and SSE.")
H2("8.1 Prepare TruERP")
STEPS(["Create a dedicated TruERP user for the bot (not an owner or super admin), in the store the bot should see. Everything the bot does, it does as this user.",
       "Create a user-bound OAuth client (as super admin). TruERP refuses client_credentials for clients without a user:",
       ])
CODE("""
curl -X POST https://api.example.com/api/v1/oauth/clients \\
  -H "Authorization: Bearer <super-admin token>" -H "Content-Type: application/json" \\
  -d '{"client_id": "goosebot", "client_name": "Goosebot",
       "grant_types": "client_credentials", "scopes": "read",
       "user_id": "<bot-user-uuid>", "store_id": "<store-uuid>"}'
# -> {"client_id":"goosebot","client_secret":"…",
#     "note":"Store client_secret now; it cannot be shown again."}
""")
T("3. Check the token belongs to the bot user and carries the expected scope:")
CODE("""
curl -s -X POST https://mcp.example.com/oauth/token \\
  -d grant_type=client_credentials -d client_id=goosebot -d client_secret=<secret>
# -> {"access_token":"eyJ…","expires_in":3600,"scope":"read",...}
curl -s https://mcp.example.com/oauth/userinfo \\
  -H "Authorization: Bearer eyJ…"
""")
T("Use <b>\"scopes\":\"read write\"</b> only for internal bots that must create documents. Rotate the secret any time with "
  + code("POST /api/v1/oauth/clients/goosebot/rotate-secret") + ".")
H2("8.2 Add the server in Goosebot")
T("<b>Settings → MCP servers → Add MCP server</b>:")
TABLE(["Field", "Value"], [
    ["Name", "TruERP"],
    ["Transport", "Auto-detect (Streamable HTTP)"],
    ["Server URL", "https://mcp.example.com/mcp?toolsets=essentials — add &amp;readonly=true for customer-facing bots"],
    ["Authentication", "OAuth 2.0 client credentials"],
    ["Token URL", "https://mcp.example.com/oauth/token (or the backend's /api/v1/oauth/token)"],
    ["Client ID / secret", "goosebot / the secret from 8.1"],
    ["Scope", "read (enforced: the token cannot change data)"],
    ["Custom headers", "Optional X-Store-ID: &lt;store-uuid&gt; for super-admin service users"],
    ["Tool timeout", "30000 ms (raise for heavy reports)"],
], [0.25, 0.75])
T("Click <b>Connect</b>: you should see <b>Connected · truerp-mcp-server 2.0.0 · Streamable HTTP · 55 tools</b>. Goosebot renews the "
  "1-hour token automatically. Use <b>Tools → Run tool</b> on get_dashboard_stats to check data comes back.")
NOTE("Goosebot blocks private addresses by default. In production use the public https URL. For a self-hosted single-tenant install "
     "with the MCP server on the same network, set <font name='Mono'>ALLOW_PRIVATE_NETWORK_FETCH=true</font> on Goosebot's API and worker "
     "and use e.g. http://host.docker.internal:8089/mcp.")
H2("8.3 Choose tools per bot")
T("On the bot's <b>Tools</b> tab: <b>MCP tools → Add MCP server → TruERP</b>, set the prefix <b>erp_</b> and tick only what the bot needs "
  "(Goosebot allows up to 60 MCP tools per bot). The staff toolsets act as the service user and can see every customer, so use them only for "
  "<b>internal</b> bots. Bots that talk to customers use the customer toolset in chapter 9.")
TABLE(["Bot type", "Tools", "Pinned inputs"], [
    ["Internal staff bot", "get_dashboard_stats, get_invoice_stats, get_outstanding_report, get_low_stock_alerts, get_sales_report, list_invoices, get_invoice, list_parties, get_party_ledger, search_hsn_codes (+ create_invoice / create_quotation if staff may create documents)",
     "none, or store_id via header"],
], [0.2, 0.5, 0.3])
NOTE("Never connect a customer-facing bot (WhatsApp, Telegram, website) to the staff toolsets: pinning a party id only scopes list tools, and "
     "get-by-id tools or prompt injection could reach other customers. Use the customer toolset (chapter 9), which the TruERP server itself restricts to one customer.", "warn")
H2("8.4 Suggested bot instructions")
CODE("""
You can look up the customer's invoices, payments, balance and our product
stock in our billing system.
- Amounts are in INR; format like Rs 1,234.50.
- Dates sent to tools must be RFC 3339 (2026-11-22T00:00:00+05:30);
  date-range filters may be YYYY-MM-DD.
- Never guess amounts. If a lookup fails, say you couldn't check right now
  and offer to connect them with the team.
""")
H2("8.5 Test and publish")
STEPS(["Use <b>Test bot</b> (draft config) and ask “What invoices are overdue?”. Open the tool trace to see erp_list_invoices and its result.",
       "For customer bots (chapter 9), message the published bot from a WhatsApp number that belongs to a test customer, and from one that doesn't: the second must be refused, not shown anyone's data.",
       "<b>Publish</b> the bot; channels use the published version only."])


# ---------------------------------------------------------------- 9 customer bots
H1("9. Customer-facing bots on WhatsApp and Telegram")
T("Customers can chat with your business on WhatsApp or Telegram and ask about <b>their own</b> bills, payments, balance and loyalty points. "
  "Two things make this safe: the customer is identified from what the <b>messaging platform</b> vouches for, never from what they type; and the "
  "<b>TruERP server</b> enforces that every answer comes from that one customer's records, whatever the AI model is asked or tricked into doing.")
H2("9.1 How it works")
STEPS(["Goosebot receives a message. WhatsApp tells it the sender's phone number. Telegram tells it the user's account id, and their phone number only if they tap <b>Share my phone number</b>.",
       "Goosebot stores that as the contact's <b>verified identity</b> (<font name='Mono'>contact.verified_identity</font>, e.g. <font name='Mono'>phone:+919876543210</font>). Flows, AI tools, the inbox and the API cannot change it.",
       "When the AI calls a customer tool such as <b>my_invoices</b>, Goosebot fills its <font name='Mono'>customer_identity</font> input from that variable. The AI never sees or chooses it.",
       "The MCP server, connected with a <b>customer-scope</b> OAuth client, asks TruERP to exchange the identity for a 15-minute token for that one customer (POST /api/v1/oauth/customer-token).",
       "TruERP's customer-portal API answers with that customer's records only. Every query is filtered by the customer in the token, so another customer's invoice id simply returns <i>not found</i>."])
H2("9.2 How each channel identifies the customer")
TABLE(["Channel", "Verified identity", "What the customer does"], [
    ["WhatsApp", "Sender's number, verified by WhatsApp", "Nothing. Matched to the party's phone (98765 43210 matches +91 98765 43210)."],
    ["Telegram — linked account", "Telegram user id", "Nothing, if they ever opened the store's Telegram link sent with an invoice or statement (TruERP saved their Telegram id on the party). Telegram ids are the same across bots, so Goosebot can run its own bot."],
    ["Telegram — not linked", "Phone from the Share my phone number button", "The bot shows the button; the customer taps it once. Telegram confirms the number belongs to the sender; a forwarded contact card of someone else is ignored."],
    ["Website chat / API", "none", "Customer tools refuse; the bot offers a human. (Add your own login hand-off if you need web access.)"],
], [0.22, 0.28, 0.5])
NOTE("If a number matches no customer, or more than one, the tool answers <b>CUSTOMER_NOT_IDENTIFIED</b> and the bot offers the team instead of guessing. "
     "Keep customer phone numbers unique in TruERP.", "info")
H2("9.3 Set up TruERP")
STEPS(["Create a service user for the bot in the store (any role; the customer token never uses its permissions on staff data).",
       "Create a client whose only scope is <b>customer</b>. TruERP refuses to mix it with other scopes or grants, and dynamically registered or sign-in clients can never receive it:"])
CODE("""
curl -X POST https://api.example.com/api/v1/oauth/clients \\
  -H "Authorization: Bearer <super-admin token>" -H "Content-Type: application/json" \\
  -d '{"client_id": "goosebot-customers", "client_name": "Customer bot",
       "grant_types": "client_credentials", "scopes": "customer",
       "user_id": "<service-user-uuid>", "store_id": "<store-uuid>"}'
""")
T("A token from this client is rejected by every staff endpoint (403); it can only be exchanged for one customer's portal token.")
H2("9.4 Set up Goosebot")
STEPS(["<b>Settings → MCP servers → Add</b>: URL " + code("https://mcp.example.com/mcp?toolsets=customer") + ", OAuth client credentials "
       + code("goosebot-customers") + " / secret, token URL " + code("https://mcp.example.com/oauth/token") + ".",
       "On the bot's <b>Tools</b> tab, add that server and tick the my_* tools below. On <b>each</b> tool pin <font name='Mono'>customer_identity</font> = "
       + code("{{contact.verified_identity}}") + ".",
       "Under built-in tools, switch on <b>Ask to verify phone</b> (request_phone_number) so the bot can show the Telegram button.",
       "Connect the bot to your WhatsApp and/or Telegram channel and publish."])
TABLE(["Tool", "What the customer can ask"], [
    ["my_account", "“What is my balance?”"],
    ["my_invoices, my_invoice", "“Show my unpaid bills”, “What did I buy on 20 November?”"],
    ["my_invoice_pdf", "“Send me the PDF of my last bill” (sent as a file)"],
    ["my_payments", "“Did you receive my payment last week?”"],
    ["my_loyalty", "“How many points do I have?”"],
    ["my_statements, my_statement_pdf", "“Send my statement for this month”"],
    ["my_support_tickets, create_my_support_ticket", "“I was charged twice — please check” (raises a ticket for the team)"],
], [0.4, 0.6], mono_cols=(0,))
H3("Suggested bot instructions")
CODE("""
You help customers of <Store> with their own bills, payments, balance and loyalty points.
- Use the my_* tools. They only ever return this customer's own records.
- If a tool says CUSTOMER_NOT_IDENTIFIED on Telegram, call request_phone_number and ask
  the customer to tap the button. Never ask them to type a phone or invoice number to
  prove who they are.
- Amounts are in INR (Rs 1,234.50). Never guess amounts.
- For complaints or wrong bills, offer create_my_support_ticket after confirming details.
""")
H2("9.5 What a Telegram conversation looks like")
TABLE(["Who", "Message"], [
    ["Customer", "Hi, how much do I owe?"],
    ["Bot (internally)", "my_account → CUSTOMER_NOT_IDENTIFIED (Telegram account not linked) → request_phone_number"],
    ["Bot", "I need to confirm it's you first. Please tap the button below. [ Share my phone number ]"],
    ["Customer", "(taps the button — Telegram sends their own number)"],
    ["Bot (internally)", "my_account with phone:+9198… → Ramesh Traders, balance Rs 4,200"],
    ["Bot", "Thanks, Ramesh! Your outstanding balance is Rs 4,200 across 2 bills. Want the PDFs?"],
], [0.2, 0.8])
H2("9.6 Guarantees and limits")
B(["Verified on a local TruERP backend: a customer's identity returned only their invoices; requesting another customer's invoice or PDF by id was refused; the customer-scope token was rejected by the staff API.",
   "The identity cannot be set by the customer, the AI, a flow, an inbox agent or the API — only by the WhatsApp/Signal/Telegram adapters.",
   "Anyone holding a customer's phone (e.g. a shared family phone) is treated as that customer, the same as for SMS and WhatsApp OTPs.",
   "Vendors are never matched; only customer parties of the bot's store.",
   "Website chat has no verified identity: connect your own login, or keep web bots to general questions."])


# ---------------------------------------------------------------- 10 staff chat
H1("10. Staff on WhatsApp and Telegram")
T("Owners, managers and staff can also use TruERP from their own WhatsApp or Telegram: “what were today's sales?”, “is the 10 kg basmati in stock?”, "
  "“make an invoice for Ramesh Traders for 5 bags”. The bot answers as <b>the TruERP user who linked that chat</b>, with that user's own role, store and "
  "permissions, so a cashier's chat can do what the cashier can do in the app and nothing more.")
NOTE("A phone number alone never opens a staff account: staff can change data, so each person links their chat once with a one-time code from their "
     "logged-in TruERP account. The code proves who owns the account; the messaging platform proves who owns the chat.", "info")
H2("10.1 How it works")
STEPS(["The staff member signs in to TruERP, opens <b>user menu → Chat access</b>, chooses what the chat may do and clicks <b>Create link code</b>.",
       "From their own phone they send the code to the business's bot, e.g. <font name='Mono'>link 7VY8-G9PS</font>. The bot calls <b>link_my_chat</b>.",
       "Goosebot sends the chat's verified identity with every MCP request in the <font name='Mono'>X-Chat-Identity</font> header. The AI never sees or sets it.",
       "The MCP server, connected with a <b>staff_chat</b> OAuth client, exchanges it for a 15-minute token for the linked user (POST /api/v1/oauth/staff-token).",
       "Every tool then runs exactly as if that user were signed in: role checks, store scoping and the audit log (which records the change under their name) all apply."])
TABLE(["Access level", "The chat can", "Who can choose it"], [
    ["View only", "Read reports, invoices, stock, parties", "everyone"],
    ["View and make changes", "Also create and change records (invoices, payments, parties, stock), within the user's role", "everyone"],
    ["Full admin", "Also super-admin tools (stores, users, importers, backups)", "owners and super admins"],
], [0.24, 0.52, 0.24])
H2("10.2 Set up TruERP")
T("Create a service user for the bot and a client whose only scope is <b>staff_chat</b>. Its token by itself is refused by every TruERP endpoint:")
CODE("""
curl -X POST https://api.example.com/api/v1/oauth/clients \\
  -H "Authorization: Bearer <super-admin token>" -H "Content-Type: application/json" \\
  -d '{"client_id": "goosebot-staff", "client_name": "Staff assistant",
       "grant_types": "client_credentials", "scopes": "staff_chat",
       "user_id": "<service-user-uuid>", "store_id": "<store-uuid>"}'
""")
H2("10.3 Set up Goosebot")
STEPS(["<b>Settings → MCP servers → Add</b>: URL " + code("https://mcp.example.com/mcp?toolsets=essentials") + ", OAuth client credentials "
       + code("goosebot-staff") + " / secret, token URL " + code("https://mcp.example.com/oauth/token") + ".",
       "Under <b>Headers</b> add " + code("X-Chat-Identity") + " with the value " + code("{{contact.verified_identity}}") + ". Goosebot fills it from the channel-verified "
       "identity only, and leaves it out where there is none (playground, web chat).",
       "On the bot's <b>Tools</b> tab tick the tools your team needs (keep it under about 25) plus <b>link_my_chat</b>, <b>unlink_my_chat</b> and <b>my_chat_access</b>. Don't pin anything.",
       "Connect the bot to your team's WhatsApp number and/or Telegram bot and publish. Use a separate bot from the customer bot."])
H3("Suggested bot instructions")
CODE("""
You help our team use TruERP from chat. Tools act as the person chatting,
with their own permissions.
- If a tool says STAFF_NOT_LINKED, tell them: open TruERP > Chat access,
  create a link code and send it here. When they send "link XXXX-XXXX",
  call link_my_chat with the code.
- Before creating, changing or deleting anything, repeat the key details
  and wait for a clear "yes".
- A permission error means their role or chat access doesn't allow it.
  Say so; don't look for workarounds.
- Amounts are INR (Rs 1,234.50). Keep replies short.
""")
H2("10.4 What a first conversation looks like")
TABLE(["Who", "Message"], [
    ["Manager", "Today's sales?"],
    ["Bot (internally)", "get_dashboard_stats → STAFF_NOT_LINKED"],
    ["Bot", "Let's link this chat first: in TruERP open Chat access, create a link code and send it here."],
    ["Manager", "link 7VY8-G9PS"],
    ["Bot (internally)", "link_my_chat → linked to Meena (manager), view and make changes"],
    ["Bot", "Done, Meena! This chat is linked to your account. Today's sales so far are Rs 48,250 across 37 bills."],
], [0.2, 0.8])
H2("10.5 Managing and revoking access")
B(["<b>Chat access</b> lists the chats linked to your account, with when each was last used. Owners and super admins can switch to <b>Show everyone</b> and unlink anyone's chat in the store.",
   "A staff member can also send “unlink me”; the bot calls <b>unlink_my_chat</b>. Unlinking takes effect within 15 minutes, when the last token expires.",
   "Deactivating a user, or removing them from the store, stops their chat at once. Role changes apply on the next request.",
   "Codes work once, expire after 10 minutes, and can only be created from a signed-in TruERP session, never through an API or chat connection."])
H2("10.6 Guarantees and limits")
B(["Verified on a local TruERP backend: an unlinked chat was refused; a manager linked Telegram and created a party (the audit log names her); a cashier's view-only WhatsApp chat could read but not create; a used code could not link another chat; deactivation and unlinking cut access.",
   "One chat, one account: an MCP session is bound to the chat that opened it, and a request for another chat on it gets 403.",
   "Whoever holds a linked phone acts as that staff member. Staff should lock their phones, and should unlink lost phones in Chat access right away.",
   "Linking is per bot: linking to the staff bot doesn't give access through any other bot or connection."])

# ---------------------------------------------------------------- 11 reference
H1("11. Reference")
H2("11.1 Connection URL options")
TABLE(["Parameter", "Example", "Effect"], [
    ["toolsets", "?toolsets=essentials,gst", "Only these toolsets or presets (default: all 723 staff tools; customer and staff_chat are opt-in)"],
    ["readonly", "?readonly=true", "Hide every tool that can change data"],
    ["include", "?toolsets=essentials&amp;include=export_stock_report_pdf", "Add individual tools"],
    ["exclude", "?exclude=delete_invoice,delete_party", "Remove individual tools"],
    ["store_id", "?store_id=&lt;uuid&gt;", "Store to act in (super admins with several stores); same as the X-Store-ID header"],
], [0.14, 0.42, 0.44], mono_cols=(0, 1))
H2("11.2 Toolsets")
counts = {}
for t in cat["tools"]:
    c = counts.setdefault(t["toolset"], [0, 0]); c[0] += 1; c[1] += t["readOnly"]
rows = [[k, str(counts.get(k, [0])[0]), str(counts.get(k, [0, 0])[1]), v] for k, v in cat["toolsets"].items()]
TABLE(["Toolset", "Tools", "Read-only", "Covers"], rows, [0.23, 0.07, 0.11, 0.59], mono_cols=(0,))
H2("11.3 Server endpoints")
TABLE(["Path", "Purpose"], [
    ["/mcp", "Streamable HTTP MCP endpoint (POST, GET, DELETE)"],
    ["/sse, /messages", "Legacy HTTP+SSE MCP transport"],
    ["/.well-known/oauth-protected-resource", "RFC 9728 metadata (also …/mcp suffix)"],
    ["/.well-known/oauth-authorization-server", "RFC 8414 metadata (also openid-configuration)"],
    ["/oauth/authorize, /oauth/token, /oauth/register, /oauth/revoke, /oauth/userinfo", "Proxied to the backend's /api/v1/oauth/*"],
    ["/health, /ready", "Liveness; readiness including the backend"],
    ["/openapi.json", "ChatGPT Custom GPT Actions schema"],
], [0.5, 0.5], mono_cols=(0,))
H2("11.4 MCP server environment variables")
TABLE(["Variable", "Default", "Purpose"], [
    ["TRUERP_API_URL", "http://localhost:8088", "Backend URL"],
    ["MCP_TRANSPORT / --transport", "stdio", "stdio or http"],
    ["MCP_PORT, MCP_HOST", "8089, 0.0.0.0", "Listen address"],
    ["MCP_PUBLIC_URL", "(Host / X-Forwarded-*)", "Exact public https origin — set in production"],
    ["MCP_TOOLSETS, MCP_READ_ONLY", "all, false", "Server-wide defaults (connections can narrow them)"],
    ["MCP_INCLUDE_TOOLS, MCP_EXCLUDE_TOOLS", "—", "Server-wide include / exclude lists"],
    ["MCP_DEFAULT_PAGE_SIZE", "25", "per_page applied to list tools when omitted"],
    ["MCP_STATELESS", "false", "No sessions: any replica serves any request"],
    ["MCP_SESSION_TTL_MINUTES, MCP_MAX_SESSIONS", "30, 1000", "Session housekeeping"],
    ["MCP_CORS_ORIGINS", "*", "Browser origins (ChatGPT/Claude call server-to-server)"],
    ["MCP_MAX_RESULT_CHARS / _DOWNLOAD_MB / _UPLOAD_MB", "60000 / 10 / 20", "Result and file size limits"],
    ["TRUERP_APP_URL", "—", "Web app base for search/fetch links"],
    ["TRUERP_PUBLIC_API_URL", "—", "Backend URL written into /openapi.json"],
    ["MCP_ALLOW_ANONYMOUS", "false", "Development only"],
    ["TRUERP_EMAIL / _PASSWORD / _TOTP_CODE", "—", "stdio login"],
    ["TRUERP_OAUTH_TOKEN / _REFRESH_TOKEN / _CLIENT_ID / _CLIENT_SECRET", "—", "stdio alternatives to a password"],
    ["TRUERP_STORE_ID, TRUERP_TIMEOUT_MS", "—, 60000", "stdio store; backend call timeout"],
], [0.42, 0.2, 0.38], mono_cols=(0, 1))
H2("11.5 OAuth client administration")
TABLE(["Request", "Purpose"], [
    ["GET /api/v1/oauth/clients", "List clients (secrets never returned; has_secret flag)"],
    ["POST /api/v1/oauth/clients", "Create; returns client_secret once. Body: client_name, redirect_uris, grant_types, scopes, is_public, user_id, store_id"],
    ["PATCH /api/v1/oauth/clients/{id}", "Change name, redirect URIs, grants, scopes, user_id / store_id"],
    ["POST /api/v1/oauth/clients/{id}/rotate-secret", "New secret; the old one stops working immediately"],
    ["POST /api/v1/oauth/customer-token", "Customer agents: customer-scope token + {phone} or {telegram_user_id} → 15-minute portal token for one customer"],
    ["POST /api/v1/oauth/staff-link, /staff-token, /staff-unlink", "Staff chat agents: redeem a link code; exchange a linked chat's identity for a 15-minute token for that user; unlink"],
    ["POST /api/v1/chat-access/codes; GET, DELETE /api/v1/chat-access/links", "Signed-in users: create a link code; list and remove linked chats (?all=true for owners)"],
    ["DELETE /api/v1/oauth/clients/{id}", "Delete and revoke its refresh tokens"],
], [0.45, 0.55], mono_cols=(0,))
T("The same operations are available as MCP tools in the <b>oauth</b> toolset (super admin, admin scope). Dynamically registered clients have ids starting with <b>dcr_</b>.")

# ---------------------------------------------------------------- 12 troubleshooting
H1("12. Troubleshooting")
TABLE(["Symptom", "Cause and fix"], [
    ["Connector creation fails or loops back to sign-in", "Metadata URLs show http:// or an internal host. Set MCP_PUBLIC_URL to the exact https origin; check X-Forwarded-Proto at the proxy."],
    ["“Unknown client_id” on the sign-in page", "The client was deleted or registered against another server. Remove the connector and add it again."],
    ["“redirect_uri is not registered”", "Pre-created client without the app's callback URL. PATCH its redirect_uris, or let the app register itself (leave client fields empty)."],
    ["“Public clients must use PKCE”", "The client did not send an S256 code_challenge. All current ChatGPT/Claude/Gemini clients do; check custom clients."],
    ["Tool error insufficient_scope", "The grant lacks write (or admin). Reconnect and tick the needed permission, or use a read tool."],
    ["Tool error 403 from TruERP", "The TruERP user lacks that permission in their role. Intended; widen the role only if appropriate."],
    ["HTTP 404 on connect", "URL must end in /mcp (or /sse). The bare host is not an MCP endpoint."],
    ["Session not found (404) after a restart", "Normal; clients re-initialize automatically. With several replicas enable sticky sessions or MCP_STATELESS=true."],
    ["Responses stall or never arrive", "Proxy buffering. Set proxy_buffering off and a long read timeout for /mcp and /sse."],
    ["Every tool returns “fetch failed”", "The MCP server cannot reach TRUERP_API_URL. Check /ready."],
    ["Data from the wrong store", "Super-admin users: pass ?store_id= or X-Store-ID; service clients: bind store_id on the OAuth client."],
    ["Goosebot: “unauthorized_client … not bound to a user”", "Set user_id on the client (PATCH /api/v1/oauth/clients/goosebot)."],
    ["Goosebot: private network address refused", "Use the public URL, or ALLOW_PRIVATE_NETWORK_FETCH=true on self-hosted single-tenant installs."],
    ["Model picks wrong tools or is slow", "Too many tools. Use ?toolsets=essentials or a few focused toolsets per connector."],
    ["Customer bot answers CUSTOMER_NOT_IDENTIFIED", "WhatsApp: the number isn't on any customer, or is on several — fix the party phone. Telegram: enable request_phone_number so the customer can share their number, or send them the store's Telegram link."],
    ["Customer tools say “not allowed to act for customers”", "The Goosebot server is connected with a staff client. Use a client whose only scope is customer."],
    ["Staff bot answers STAFF_NOT_LINKED", "The chat isn't linked (or was unlinked). The user creates a code in Chat access and sends “link CODE”. If it keeps happening, check the X-Chat-Identity header on the Goosebot server."],
    ["Staff bot answers STAFF_NOT_IDENTIFIED", "No verified identity reached the server: the header is missing, or the channel (web chat, playground) has none."],
    ["“That link code is wrong, already used or expired”", "Codes work once and last 10 minutes. Create a new one; make sure the right store is selected when creating it."],
    ["Large report truncated", "Results are capped at 60 000 characters. Narrow dates or filters, page through, or use the PDF/Excel export tool."],
], [0.34, 0.66])

# ---------------------------------------------------------------- appendix
story.append(PageBreak())
H1("Appendix A. Tool catalogue")
T("Every tool, grouped by toolset. <b>R</b> = read-only, <b>W</b> = changes data, <b>D</b> = destructive (cannot be undone; clients ask for confirmation). "
  "Generated from the server with " + code("node dist/index.js --list-tools") + ".")
by = {}
for t in cat["tools"]: by.setdefault(t["toolset"], []).append(t)
for ts in cat["toolsets"]:
    tools = by.get(ts, [])
    if not tools: continue
    story.append(CondPageBreak(30 * mm))
    story.append(P("%s <font color='#5b6275' size='8'>— %d tools · %s</font>" % (ts, len(tools), cat["toolsets"][ts]), "h3"))
    items = ["%s %s" % ("R" if t["readOnly"] else ("D" if t["destructive"] else "W"), t["name"]) for t in tools]
    ncol = 3
    rows = (len(items) + ncol - 1) // ncol
    cols = [items[i * rows:(i + 1) * rows] for i in range(ncol)]
    data = [[Paragraph(cols[c][r] if r < len(cols[c]) else "", st["cat"]) for c in range(ncol)] for r in range(rows)]
    t = Table(data, colWidths=[(W - 2 * M) / ncol] * ncol)
    t.setStyle(TableStyle([("LEFTPADDING", (0, 0), (-1, -1), 2), ("TOPPADDING", (0, 0), (-1, -1), 0.6), ("BOTTOMPADDING", (0, 0), (-1, -1), 0.6)]))
    story.append(t)

H1("Appendix B. Essentials preset")
T("The 55 tools exposed by <b>?toolsets=essentials</b>, the recommended starting point for ChatGPT, Claude and Gemini:")
story.append(Paragraph(", ".join(cat["essentials"]), st["cat"]))

doc.multiBuild(story)
print("wrote", OUT)
