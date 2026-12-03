"""Diagram - a browser reaches the sandboxed agent through the agent relay
(content/agent-security/sandbox/connect-a-ui.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "The console never holds the gateway's certificate; a relay does", 24)

d.box(40, 150, 170, 90, "Browser", "k8s", 18, sub="the operator")
d.box(290, 150, 200, 90, "Console", "k8s", 17, sub="water-plant-ui\nplain HTTP to the agent")
d.arrow(210, 195, 290, 195, "Route (https)", C["k8s"][0], lx=215, ly=168, size=12)

d.box(570, 150, 210, 90, "agent-relay", "os", 17, sub="nginx with the client\ncertificate (mTLS)")
d.arrow(490, 195, 570, 195, None, C["k8s"][0])
d.text(492, 245, "http://agent-relay:8787", 12, C["k8s"][0])

d.box(860, 150, 200, 90, "OpenShell gateway", "os", 17, sub="routes by Host header")
d.arrow(780, 195, 860, 195, None, C["os"][0])
d.text(778, 110, "https + mTLS\nHost: default--hermes--openai.openshell.localhost", 12, C["os"][0])

d.box(1140, 150, 200, 90, "Sandbox", "agent", 17, sub="service exposed:\n127.0.0.1:8080")
d.arrow(1060, 195, 1140, 195, "exec tunnel", C["os"][0], lx=1064, ly=248, size=12)

d.box(40, 320, 1300, 70, "Only the relay holds the certificate. The console keeps the same contract it has with any agent: an OpenAI-style chat endpoint.", "note", 14)
d.save(sys.argv[1])
