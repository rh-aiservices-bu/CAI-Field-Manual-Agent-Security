"""Diagram - the realm model (content/agent-security/user-permissions/_index.md).
Left to right: a human in the realm -> one client per MCP server holding one role
per tool -> a token that carries those roles -> the gateway reads them."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Who may do what: roles in a realm become permissions in a token, and the gateway reads the token", 22)

# the realm
d.frame(40, 70, 760, 470, "Keycloak realm (one per tenant)", "kc", 18)
d.box(70, 150, 200, 110, "User: operator", "kc", 18, sub="logs in with a password\n(later: the agent acts for them)")
d.box(70, 320, 200, 90, "Public client", "kc", 16, sub="mcp-gateway\nwhat tokens are issued through")

d.box(360, 110, 410, 110, "Client <ns>/telemetry-mcp", "kc", 16,
      sub="roles: tool:get_pump_status, tool:get_reservoir_level,\ntool:get_water_quality, ... (one per tool)")
d.box(360, 250, 410, 90, "Client <ns>/maintenance-mcp", "kc", 16,
      sub="roles: tool:create_work_order, tool:list_work_orders, ...")
d.box(360, 370, 410, 90, "Client <ns>/control-mcp", "kc", 16,
      sub="roles: tool:stop_pump, tool:emergency_shutdown, ...")
d.arrow(270, 190, 360, 165, None, C["kc"][0])
d.arrow(270, 205, 360, 295, None, C["kc"][0])
d.arrow(270, 220, 360, 415, None, C["kc"][0])
d.text(284, 136, "holds roles", 13, C["kc"][0])
d.text(400, 568, "Client names equal the x-mcp-servername the broker stamps on each call,", 13, "#5c5f66")
d.text(400, 586, "so the gateway can find the right role list by the server's name.", 13, "#5c5f66")

# the token
d.box(940, 150, 300, 230, "Access token (JWT)", "kc", 18,
      sub='preferred_username: operator\nazp: mcp-gateway\nresource_access:\n  <ns>/telemetry-mcp: [tool:..., ...]\n  <ns>/maintenance-mcp: [...]\n  <ns>/control-mcp: [...]\nexp: +30 min')
d.arrow(800, 265, 940, 265, "password grant", C["kc"][0], lx=812, ly=240, size=13)

# the gateway
d.box(1360, 180, 280, 170, "MCP Gateway", "gw", 18,
      sub="on tools/call <tool> to <server>:\n'tool:<tool>' in\nresource_access[<server>].roles ?\nyes -> forward   no -> 403")
d.arrow(1240, 265, 1360, 265, "Bearer token\non every call", C["gw"][0], lx=1252, ly=222, size=13)
d.box(940, 420, 700, 90, "Revoke a role here, and the NEXT token no longer carries it. Roles are read from the token,\nnot looked up live: a token already issued keeps working until it expires or is replaced.", "note", 14)
d.save(sys.argv[1])
