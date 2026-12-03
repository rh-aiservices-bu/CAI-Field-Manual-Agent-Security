"""Diagram - the two-stage token exchange (content/agent-security/agent-identity/attested-identity.md).
The gateway exchanges the stored operator token with its own badge for a token addressed to
one sandbox; the supervisor exchanges that with the sandbox's badge for the final token and
places it on the request. The agent sends no credential."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "Two exchanges, two badges, one token that names both the human and the agent", 24)
d.box(330, 60, 640, 80, "Keycloak realm", "kc", 18, sub="trusts SPIRE's keys; both clients authenticate with a badge, not a secret")
d.box(40, 240, 240, 110, "Operator token", "kc", 17, sub="stored in the gateway\n(broker-only: never enters\nthe sandbox)")
d.box(330, 240, 270, 110, "OpenShell gateway", "os", 18, sub="client: delegation-broker\nsigns with ITS badge")
d.box(700, 240, 270, 110, "Supervisor", "os", 18, sub="client: the sandbox's SPIFFE ID\nsigns with the SANDBOX badge")
d.box(1070, 240, 290, 110, "MCP Gateway", "gw", 18, sub="verifies the final token:\nsub = operator\nazp = sandbox SPIFFE ID")
d.box(700, 440, 270, 90, "Agent", "agent", 18, sub="tool call, no credential\n(any header it sends is replaced)")
d.arrow(280, 295, 330, 295, None, C["kc"][0])
d.arrow(430, 240, 430, 140, "1  operator token\n   + gateway badge", C["kc"][0], lx=300, ly=165, size=12)
d.arrow(500, 140, 500, 240, "intermediate token,\naud = this sandbox", C["kc"][0], lx=515, ly=165, size=12)
d.arrow(600, 295, 700, 295, "intermediate\ntoken", C["os"][0], lx=612, ly=300, size=12)
d.arrow(800, 240, 800, 140, "2  intermediate token\n   + sandbox badge", C["kc"][0], lx=665, ly=165, size=12)
d.arrow(870, 140, 870, 240, "final token", C["kc"][0], lx=885, ly=180, size=12)
d.arrow(835, 440, 835, 350, None, C["agent"][0])
d.arrow(970, 295, 1070, 295, "Authorization: Bearer <final token>\nplaced by the proxy", C["os"][0], lx=935, ly=360, size=12)
d.box(1070, 440, 290, 80, "The final token is cached 300 s.\nA re-stamp of the operator token\ndrops the cache.", "note", 13)
d.save(sys.argv[1])
