"""Diagram - the gate's decision (content/agent-security/user-permissions/gate-tools-on-user.md).
Left to right: one tool call crosses the gateway twice; each listener asks Authorino one question."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "One tool call, two questions: is the caller authenticated, and does the user hold the tool's role", 22)

d.box(40, 210, 200, 110, "MCP client", "agent", 18, sub="the agent, or\nscripts/mcp-call.sh")
d.arrow(240, 265, 330, 265, None, C["agent"][0])
d.text(246, 288, "tools/call\n+ Bearer", 12, C["agent"][0])

d.frame(330, 60, 980, 490, "MCP Gateway (one Envoy, two listeners)", "gw", 18)
d.box(360, 210, 250, 110, "Listener mcp (public)", "gw", 16,
      sub="mcp-auth-policy:\nvalid JWT from the realm?")
d.arrow(610, 265, 700, 265, None, C["gw"][0])
d.box(700, 210, 220, 110, "Broker", "gw", 16,
      sub="picks the server for the tool,\nstamps x-mcp-servername\nand x-mcp-toolname")
d.arrow(920, 265, 1010, 265, None, C["gw"][0])
d.box(1010, 210, 270, 110, "Listener mcps (internal)", "gw", 16,
      sub="mcp-authz-policy:\n'tool:'+toolname in\nresource_access[servername].roles?")

# refusals
d.arrow(485, 320, 485, 410, "no", C["bad"][0], lx=495, ly=355, size=14)
d.box(380, 410, 210, 70, "401 Unauthorized", "bad", 16, sub="Authentication required.")
d.arrow(1145, 320, 1145, 410, "no", C["bad"][0], lx=1155, ly=355, size=14)
d.box(1030, 410, 230, 70, "403 Forbidden", "bad", 16, sub="Insufficient permissions\nfor this tool.")

# authorino
d.box(680, 100, 300, 80, "Authorino", "gw", 16, sub="answers both questions, per request,\nfrom the two AuthPolicy objects")
d.arrow(680, 150, 500, 210, None, C["gw"][0], dashed=True)
d.arrow(980, 150, 1130, 210, None, C["gw"][0], dashed=True)

# yes -> server
d.arrow(1280, 265, 1380, 265, "yes", C["os"][0], lx=1322, ly=240, size=14)
d.box(1380, 210, 200, 110, "MCP server", "k8s", 18, sub="telemetry-mcp\nno auth logic of its own")
d.save(sys.argv[1])
