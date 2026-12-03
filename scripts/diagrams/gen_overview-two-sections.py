"""Diagram 1 - the two sections at a glance (content/agent-security/_index.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Agent security in two sections: put the agent in a box, then give it a name", 26)

# Section I frame
d.frame(20, 70, 760, 560, "Sandbox the agent (OpenShell)", "os", 20)
d.frame(50, 130, 330, 300, "Sandbox pod", "os", 15)
d.box(80, 180, 270, 90, "Agent", "agent", 20, sub="decides what to call\nholds only placeholders")
d.box(80, 310, 270, 90, "Supervisor", "os", 18, sub="PID 1 - enforces policy\nswaps placeholders for real keys")
d.arrow(215, 270, 215, 308, color=C["agent"][0])
d.box(430, 130, 320, 80, "OpenShell gateway", "os", 18, sub="keeps the real credentials\nowns the policy")
d.arrow(350, 355, 430, 170, "policy and\nplaceholders", C["os"][0], dashed=True, lx=300, ly=118, size=13)
d.box(430, 250, 320, 70, "Model endpoint", "k8s", 16, sub="door 1: key injected at egress")
d.box(430, 345, 320, 70, "MCP Gateway -> tools", "gw", 16, sub="door 2: one front door to every tool")
d.box(430, 440, 320, 70, "MLflow", "ml", 16, sub="door 3: the agent's own traces")
for y in (285, 380, 475):
    d.arrow(350, 360, 430, y, color=C["os"][0])
d.box(50, 470, 330, 130, "Result of this section:\nthe agent reaches a model, calls tools\nand leaves traces, and holds no secret.\nThe next section adds WHO is asking.", "note", 15)

# Section II frame
d.frame(820, 70, 720, 560, "Give the agent an identity", "kc", 20)
d.box(850, 130, 300, 100, "Gate tools on the user", "kc", 17,
      sub="Keycloak roles -> tool permissions\nthe gateway requires a token")
d.box(1200, 130, 310, 100, "Attested agent identity", "spire", 17,
      sub="SPIRE badge for the sandbox\none token naming human AND agent")
d.box(850, 280, 660, 100, "The gateway's question changes", "gw", 17,
      sub="first: no question  ->  then: does the HUMAN hold tool:X?  ->  then: ... AND is the caller the attested AGENT?")
d.box(850, 430, 660, 90, "Verified provenance", "ml", 17,
      sub="the gateway stamps who asked + which agent, nested inside the agent's own trace")
d.arrow(1000, 230, 1000, 278, color=C["kc"][0])
d.arrow(1355, 230, 1355, 278, color=C["spire"][0])
d.arrow(1180, 380, 1180, 428, color=C["gw"][0])
d.box(850, 545, 660, 60, "Credential in the box:  none  ->  the human's token  ->  a placeholder, swapped at the door", "note", 14)

# The bridge arrow between sections
d.arrow(780, 380, 820, 380, None, C["gw"][0])
d.text(700, 648, "one gateway - now asking questions before it forwards a tool call", 14, C["gw"][0])

d.save(sys.argv[1] if len(sys.argv) > 1 else "diagrams/overview-two-sections.excalidraw")
