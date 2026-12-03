"""Diagram - the identity section at a glance (content/agent-security/agent-identity/_index.md).
Left to right: SPIRE issues badges by where a workload runs -> the gateway and the sandbox
each hold one -> Keycloak, which trusts SPIRE's keys, mints one token naming both the human
and the agent -> the MCP Gateway checks both."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "A badge for software: issued for where it runs, never a secret it knows", 24)
d.box(40, 170, 250, 120, "SPIRE", "spire", 20, sub="the passport office:\nlooks at the pod, not at a form,\nand issues a short-lived badge")
d.box(400, 70, 280, 90, "OpenShell gateway", "os", 18, sub="badge: spiffe://.../sa/<release>\nholds the operator's token")
d.box(400, 290, 280, 90, "Sandbox (supervisor)", "os", 18, sub="badge: spiffe://.../sa/<release>-sandbox\nthe agent runs inside, holds nothing")
d.arrow(290, 200, 400, 120, "badge", C["spire"][0], lx=320, ly=140, size=13)
d.arrow(290, 260, 400, 330, "badge", C["spire"][0], lx=320, ly=300, size=13)
d.box(790, 170, 290, 120, "Keycloak realm", "kc", 18, sub="trusts SPIRE's public keys\nmints ONE token:\nsub = operator, azp = the sandbox")
d.arrow(680, 115, 790, 190, "exchange #1, signed\nwith the gateway badge", C["kc"][0], lx=700, ly=60, size=12)
d.arrow(680, 335, 790, 270, "exchange #2, signed\nwith the sandbox badge", C["kc"][0], lx=700, ly=392, size=12)
d.box(1180, 300, 300, 110, "MCP Gateway", "gw", 18, sub="asks two questions:\ndoes the operator hold the role?\nis the caller the agent?")
d.arrow(680, 360, 1180, 360, "tool call + token (placed by the supervisor)", C["os"][0], lx=760, ly=338, size=13)
d.arrow(1080, 230, 1180, 300, "public keys", C["kc"][0], dashed=True, lx=1150, ly=215, size=12)
d.box(40, 320, 250, 90, "No password anywhere in the box.\nA badge expires in 5 minutes\nand cannot be copied elsewhere.", "note", 13)
d.save(sys.argv[1])
