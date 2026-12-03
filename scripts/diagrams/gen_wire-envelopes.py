"""Diagram - what the request carries at each boundary (reference/architecture).

Top to bottom, one card per boundary: the request line, the headers that matter,
and the body. The right-hand column says what was added or removed on the way in.
One idea: the body is constant, the envelope is not."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "One tool call: what the envelope carries at each boundary", 24)
d.text(40, 44, "The JSON-RPC body never changes. Everything that decides the call is in the headers, and each hop adds or drops exactly one thing.", 14, "#5c5f66")

CARD_X, CARD_W, H, GAP = 40, 740, 112, 34
NOTE_X, NOTE_W = 830, 560

rows = [
    ("agent", "1. Agent -> supervisor   (inside the sandbox)",
     "POST /mcp   Authorization: (none)\n{\"method\":\"tools/call\",\"params\":{\"name\":\"telemetry_get_pump_status\"}}",
     "note", "The agent holds no credential. The supervisor's proxy intercepts\nthis connection because the policy's mcp_gateway rule allows it."),
    ("os", "2. Supervisor -> Envoy, listener mcp",
     "POST /mcp   Authorization: Bearer <access token>\nsame body",
     "os", "+ Authorization, placed by the proxy at egress.\nOnly for the host, port and path the provider profile declares."),
    ("gw", "3. Broker -> Envoy, listener mcps",
     "POST /mcp   Host: telemetry-mcp.mcp.local\nx-mcp-servername / x-mcp-toolname / x-mcp-method\nsame body",
     "gw", "+ the three x-mcp-* headers, and a new Host.\nThis is the hop the authorization policy can actually read."),
    ("gw", "4. Authorino -> Envoy   (the decision)",
     "allow + x-agent-actor: {\"chain\":[{subject: operator},\n{agent: spiffe://.../agentsec-openshell-sandbox}]}   or 403",
     "gw", "+ x-agent-actor, created here and nowhere else.\nThe only component that has verified both principals."),
    ("k8s", "5. Envoy -> MCP server",
     "POST /mcp   x-agent-actor: <the chain>\nAuthorization: (removed)\nsame body",
     "bad", "- Authorization. The tool server never sees a token:\nthe gate already decided, so there is nothing left to check."),
    ("k8s", "6. MCP server -> your API",
     "GET /pumps/4   (no headers of interest)",
     "note", "Identity stops one hop short of the data.\nThe example's API is unauthenticated by design."),
]

y = 95
for kind, title, wire, nkind, note in rows:
    d.box(CARD_X, y, CARD_W, H, title, kind, 16, sub=wire)
    d.box(NOTE_X, y + 14, NOTE_W, H - 28, note, nkind, 13)
    nxt = y + H + GAP
    if nxt < 95 + len(rows) * (H + GAP) - GAP:
        d.arrow(CARD_X + CARD_W / 2, y + H, CARD_X + CARD_W / 2, nxt, None, "#5c5f66")
    y = nxt

d.save(sys.argv[1])
