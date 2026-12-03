"""Diagram - one door to every tool (content/agent-security/sandbox/tools-through-the-gateway.md).
Left to right: sandbox -> Envoy public listener -> broker -> Envoy internal listener
-> MCP server -> the application behind it. The AdminNetworkPolicy closes the side door."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "A tool call crosses the gateway twice, and nothing reaches a tool any other way", 24)

d.box(40, 170, 200, 100, "Sandbox", "os", 18, sub="agent + supervisor\npolicy rule: mcp_gateway")
d.frame(300, 90, 620, 300, "MCP Gateway (one Gateway, one Envoy, one broker)", "gw", 17)
d.box(330, 150, 180, 90, "Envoy listener: mcp", "gw", 15, sub="public, port 8080\nwhat the agent dials")
d.box(560, 150, 150, 90, "Broker", "gw", 16, sub="federates tools\npicks the server")
d.box(760, 150, 140, 90, "Envoy listener:\nmcps", "gw", 14, sub="internal\n<server>.mcp.local")
d.arrow(240, 200, 330, 200, None, C["agent"][0])
d.text(40, 130, "tools/call telemetry_get_pump_status", 12, C["agent"][0])
d.arrow(510, 195, 560, 195, None, C["gw"][0])
d.arrow(710, 195, 760, 195, None, C["gw"][0])
d.text(715, 258, "x-mcp-servername\nx-mcp-toolname", 12, C["gw"][0])
d.box(330, 290, 570, 70, "Later: Authorino checks a token here (mcp) and a role here (mcps)", "note", 14)

d.box(1000, 150, 170, 90, "MCP server", "k8s", 16, sub="telemetry-mcp\nspeaks MCP")
d.box(1240, 150, 150, 90, "Application", "k8s", 16, sub="plant-api\nholds the state")
d.arrow(900, 195, 1000, 195, "get_pump_status", C["gw"][0], lx=905, ly=168, size=12)
d.arrow(1170, 195, 1240, 195, None, C["k8s"][0])

# the side door
d.arrow(140, 270, 140, 455, None, C["bad"][0], dashed=True)
d.arrow(140, 455, 1000, 455, None, C["bad"][0], dashed=True)
d.box(1000, 420, 170, 70, "DENIED", "bad", 16, sub="AdminNetworkPolicy:\ngateway and broker only")
d.text(300, 430, "a pod calling telemetry-mcp:8080 directly - the operator's own NetworkPolicy would allow it", 13, C["bad"][0])
d.save(sys.argv[1])
