"""Diagram - what the token the gateway sees carries, section by section
(content/agent-security/agent-identity/attested-identity.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "The token the MCP Gateway sees, as the manual proceeds", 24)
d.text(40, 60, "Sandbox section", 18, C["k8s"][0]); d.text(470, 60, "Gate tools on the user", 18, C["kc"][0]); d.text(900, 60, "Attested agent identity", 18, C["spire"][0])
d.box(40, 100, 380, 230, "no token", "k8s", 20, sub="the gateway is open\nanyone in the namespace can call any tool")
d.box(470, 100, 380, 230, "operator's token (password grant)", "kc", 16,
      sub="iss  the realm\nsub  operator\nazp  mcp-gateway (the public client)\nresource_access  the operator's 18 tool roles\nexp  30 minutes\n\nheld INSIDE the sandbox; the agent IS the operator")
d.box(900, 100, 400, 230, "exchanged token", "spire", 16,
      sub="iss  the realm\nsub  operator\nazp  spiffe://.../sa/<release>-sandbox\naud  http://<mcp gateway>:8080/mcp\nresource_access  operator's roles AND agent's delegable set\nexp  30 minutes, cached 5\n\nnever inside the sandbox; the proxy places it")
d.arrow(420, 215, 470, 215, None, C["kc"][0]); d.text(395, 345, "+ Keycloak realm, AuthPolicy", 13, C["kc"][0])
d.arrow(850, 215, 900, 215, None, C["spire"][0]); d.text(800, 345, "+ SPIRE badges, token exchange", 13, C["spire"][0])
d.save(sys.argv[1])
