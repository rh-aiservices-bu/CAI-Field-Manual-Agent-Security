"""Diagram - what per-tool narrowing changes in the exchange
(content/agent-security/experimental/per-tool-tokens.md). Two rows, today vs the
patch: the only difference is what the supervisor asks for and what the token carries."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "The exchange today, and with per-tool minting: one field changes", 24)

def row(y, title, kind, sel, scopes, roles, note):
    d.frame(40, y, 1300, 190, title, kind, 17)
    d.box(70, y + 50, 230, 90, "Agent", "agent", 16, sub="tools/call get_pump_status\nto /mcp (tool in the body)")
    d.arrow(300, y + 95, 360, y + 95, None, C["agent"][0])
    d.box(360, y + 50, 280, 90, "Supervisor picks a credential", "os", 15, sub=sel)
    d.arrow(640, y + 95, 700, y + 95, "token exchange", C["os"][0], lx=612, ly=y + 32, size=12)
    d.box(700, y + 50, 260, 90, "Keycloak mints", "kc", 15, sub=scopes)
    d.arrow(960, y + 95, 1020, y + 95, None, C["kc"][0])
    d.box(1020, y + 50, 300, 90, "Token the gateway sees", "gw", 15, sub=roles)
    d.text(70, y + 150, note, 13, "#5c5f66")

row(70, "Today (validated): selection by host, port and path", "k8s",
    "key: host, port, /mcp\nsame key for every tool",
    "scopes: the agent client's\ndefault tool-* set",
    "roles: operator's roles INTERSECTED\nwith the agent's set (18 today)",
    "Every tool call carries every role the agent may be delegated. One token per 300 s cache window.")
row(300, "With the patch (EXPERIMENTAL, supervisor half unproven): selection by tool", "bad",
    "key: host, port, /mcp,\nmcp=tools/call/get_pump_status",
    "scopes: tool-get_pump_status\n(one optional scope requested)",
    "roles: tool:get_pump_status only",
    "Needs protocol: mcp on the endpoint (rest never parses the body), patched gateway + supervisor + CLI together, sandbox recreated.")

d.save(sys.argv[1])
