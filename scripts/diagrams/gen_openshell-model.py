"""Diagram - how OpenShell keeps a credential out of the agent's hands
(content/agent-security/sandbox/openshell-gateway.md).
Left to right: you store the key in the gateway -> the sandbox gets a placeholder
-> the supervisor swaps it for the key at the door -> the model endpoint."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "A credential the agent can use but never read", 24)

# 1. the operator stores the key in the gateway
d.box(40, 120, 230, 90, "You", "k8s", 18, sub="openshell provider create\n--credential OPENAI_API_KEY=...")
d.box(40, 290, 230, 120, "OpenShell gateway", "os", 18, sub="encrypted credential store\nprofile: which host the key\nmay be sent to")
d.arrow(155, 210, 155, 290, "the real key, once", C["k8s"][0], lx=165, ly=238, size=13)

# 2. the sandbox pod
d.frame(360, 70, 560, 420, "Sandbox pod", "os", 18)
d.box(400, 130, 200, 100, "Agent", "agent", 20, sub="sees only\nOPENAI_API_KEY=\nopenshell:resolve:env:...")
d.box(680, 130, 200, 100, "Supervisor", "os", 18, sub="first process\nproxies every connection")
d.arrow(270, 330, 400, 330, None, C["os"][0], dashed=True)
d.text(272, 294, "placeholder + policy\n(not the key)", 12, C["os"][0])
d.box(400, 290, 480, 90, "Proxy at the door", "os", 15, sub="request leaves -> placeholder matched against the profile\n-> real key written into the header")
d.arrow(600, 180, 680, 180, None, C["agent"][0])
d.text(585, 108, "Authorization: Bearer <placeholder>", 12, C["agent"][0])
d.arrow(780, 230, 780, 290, None, C["os"][0])
d.box(400, 405, 480, 60, "Any other destination, or any binary not on the rule: DENIED in the audit log", "bad", 13)

# 3. the destination
d.box(1010, 280, 300, 100, "Model endpoint", "k8s", 18, sub="receives\nAuthorization: Bearer <real key>")
d.arrow(880, 330, 1010, 330, "only to the\nprofile's host", C["os"][0], lx=890, ly=292, size=12)

d.box(1010, 120, 300, 110, "What this buys", "note", 15, sub="an agent tricked into printing its\nenvironment leaks a placeholder\nthat works only from inside this box")
d.save(sys.argv[1])
