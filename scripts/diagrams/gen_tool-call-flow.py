"""Diagram - one tool call, hop by hop (reference/architecture).
Top to bottom, the eighteen hops in four bands: the question comes in, the
identity is minted, the gate decides, the tool runs. Each arrow is labelled
with what is actually on the wire."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "One tool call, hop by hop", 26)
d.text(40, 44, "Left to right: what travels on each arrow. Numbers are the hops the Architecture page lists.", 15, "#5c5f66")

# Band 1: the question comes in
d.text(40, 90, "THE QUESTION COMES IN", 15, C["agent"][0])
d.box(40, 120, 220, 90, "Human + UI", "k8s", 18, sub="water-plant-ui")
d.arrow(260, 165, 340, 165, "1. POST /chat", C["k8s"][0], lx=262, ly=138, size=12)
d.box(340, 120, 220, 90, "Agent relay", "k8s", 16, sub="holds the gateway's\nclient certificate")
d.arrow(560, 165, 640, 165, "2. over mTLS", C["k8s"][0], lx=562, ly=138, size=12)
d.frame(640, 90, 560, 420, "Sandbox pod", "os")
d.box(670, 130, 230, 90, "Agent", "agent", 20, sub="decides to call a tool")
d.box(940, 130, 230, 90, "Supervisor", "os", 18, sub="PID 1; the proxy")
d.arrow(900, 175, 940, 175, "3. tools/call", C["agent"][0], lx=846, ly=222, size=12)

# Band 2: the identity is minted
d.text(40, 260, "THE IDENTITY IS MINTED (only when no cached token)", 15, C["spire"][0])
d.box(670, 300, 230, 80, "Workload API\nsocket", "spire", 15)
d.arrow(1000, 220, 760, 300, "4. FetchJWTSVID -> the sandbox's badge", C["spire"][0], lx=620, ly=252, size=12)
d.box(940, 300, 230, 170, "What the supervisor\nnow holds", "note", 14,
      sub="its own SVID (5 min)\nno operator credential\nno Keycloak token")
d.box(1260, 120, 260, 100, "OpenShell gateway", "os", 18, sub="holds the operator's token\nhas its own SVID")
d.arrow(1170, 160, 1260, 160, "5. intermediate, please", C["os"][0], lx=1172, ly=132, size=12)
d.box(1600, 120, 300, 120, "Keycloak (the realm)", "kc", 20, sub="two federated clients:\ndelegation-broker, the agent")
d.arrow(1520, 150, 1600, 150, "6. exchange #1\n(gateway SVID + stored token)", C["kc"][0], lx=1522, ly=96, size=12)
d.arrow(1600, 200, 1520, 200, "7. intermediate token\naud = sandbox SPIFFE ID", C["kc"][0], lx=1522, ly=206, size=12)
d.arrow(1260, 210, 1170, 240, "8. intermediate only", C["os"][0], lx=1178, ly=236, size=12)
d.arrow(1170, 330, 1600, 240, "9. exchange #2 (sandbox SVID + intermediate)", C["kc"][0], lx=1300, ly=300, size=12)
d.arrow(1600, 260, 1170, 400, "10. FINAL token: sub=operator, azp=sandbox SPIFFE ID,\n      roles = operator ∩ agent", C["kc"][0], lx=1300, ly=380, size=12)
d.box(1600, 300, 300, 90, "SPIRE OIDC provider", "spire", 16, sub="Keycloak verifies both SVIDs\nagainst this JWKS")
d.arrow(1750, 300, 1750, 240, None, C["spire"][0], dashed=True)

# Band 3: the gate decides
d.text(40, 550, "THE GATE DECIDES", 15, C["gw"][0])
d.frame(640, 580, 860, 300, "MCP Gateway (one Envoy, two listeners)", "gw")
d.box(670, 630, 300, 110, "listener mcp", "gw", 18, sub="mcp-auth-policy:\na valid realm JWT, or 401")
d.box(1040, 630, 300, 110, "listener mcps", "gw", 18, sub="mcp-authz-policy:\ntool:X in roles AND azp == agent")
d.box(670, 770, 670, 90, "broker (hair-pin between the two listeners)", "k8s", 15,
      sub="stamps x-mcp-servername, x-mcp-toolname, x-mcp-method on the way through")
d.arrow(1050, 470, 820, 630, "11. tools/call + Bearer <final token>\n(placed by the proxy, only for this host)", C["gw"][0], lx=560, ly=530, size=12)
d.arrow(970, 685, 1040, 685, "12-13", C["gw"][0], lx=980, ly=660, size=12)
d.box(1380, 630, 110, 110, "Authorino", "gw", 15, sub="decides")
d.arrow(1340, 685, 1380, 685, "14. check", C["gw"][0], lx=1340, ly=660, size=12)
d.box(1600, 600, 300, 110, "On allow: writes\nx-agent-actor", "gw", 15,
      sub='{"chain":[{subject: operator},\n{agent: spiffe://.../sandbox}]}')
d.arrow(1490, 685, 1600, 655, "15", C["gw"][0], lx=1530, ly=660, size=12)
d.box(1600, 760, 300, 90, "On deny: 403\n\"Insufficient permissions\"", "bad", 15)
d.arrow(1490, 700, 1600, 800, "15'", C["bad"][0], lx=1530, ly=770, size=12)

# Band 4: the tool runs
d.text(40, 930, "THE TOOL RUNS", 15, C["k8s"][0])
d.box(640, 960, 300, 90, "MCP server", "k8s", 18, sub="telemetry-mcp, ...\nnever reads the Bearer")
d.box(1040, 960, 300, 90, "Your API", "k8s", 18, sub="plant-api in the example\nno identity reaches it")
d.arrow(1190, 740, 790, 960, "16. JSON-RPC body + x-agent-actor\n(Bearer NOT forwarded)", C["k8s"][0], lx=790, ly=905, size=12)
d.arrow(940, 1005, 1040, 1005, "17. GET /pumps/4", C["k8s"][0], lx=945, ly=980, size=12)
d.arrow(640, 1005, 150, 220, "18. the answer travels back, unchecked", C["k8s"][0], dashed=True, lx=160, ly=600, size=12)
d.box(1420, 960, 480, 90, "Only tools/call makes hop 12-13. initialize, tools/list and pings\ngo straight from the broker to the MCP server's Service.", "note", 13)
d.save(sys.argv[1])
