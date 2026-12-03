"""Diagram - credential posture across the three stages (reference/credential-posture).
What is in the box, and what reaches the gateway, in the sandbox section, the
gate-on-the-user section and the attested-identity section."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "What is inside the box, stage by stage", 26)
cols = [
    ("Sandbox the agent", "os",
     "In the box:\nmodel key placeholder\nno MCP token at all",
     "On the wire to the gateway:\nno Authorization header",
     "The gateway asks:\nnothing (open)"),
    ("Gate tools on the user", "kc",
     "In the box:\nthe OPERATOR'S PASSWORD\n+ a 30-minute token",
     "On the wire to the gateway:\nBearer <operator token>\nazp = mcp-gateway",
     "The gateway asks:\ndoes the operator hold tool:X?"),
    ("Attested agent identity", "spire",
     "In the box:\na dummy marker only\nno password, no token",
     "On the wire to the gateway:\nBearer <exchanged token>\nsub = operator\nazp = the sandbox's SPIFFE ID",
     "The gateway asks:\ndoes the operator hold tool:X\nAND is the caller the agent?"),
]
for i, (title, kind, inbox, wire, asks) in enumerate(cols):
    x = 40 + i * 440
    d.frame(x, 70, 400, 560, title, kind)
    d.box(x + 30, 130, 340, 120, inbox, "bad" if i == 1 else kind, 15)
    d.arrow(x + 200, 250, x + 200, 300, None, C[kind][0])
    d.box(x + 30, 300, 340, 130, wire, kind, 14)
    d.arrow(x + 200, 430, x + 200, 480, None, C[kind][0])
    d.box(x + 30, 480, 340, 120, asks, "gw", 14)
d.box(40, 660, 1280, 90, "The red box is the only stage where a secret sits inside the sandbox. It exists so the gate can be shown with a plain token first;\nthe attested stage removes it: the OpenShell gateway holds the operator's token, and the supervisor places the exchanged token at egress.", "note", 14)
d.save(sys.argv[1])
