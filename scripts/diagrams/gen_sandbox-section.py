"""Diagram - what the box allows (content/agent-security/sandbox/_index.md).
Left to right: the gateway holds keys and policy -> the pod (agent, supervisor,
the two kinds of policy) -> the three doors."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "The box: the agent only leaves through doors you opened, and never carries a key", 24)

# Left: the control plane
d.box(40, 150, 240, 110, "OpenShell gateway", "os", 18, sub="keeps the real credentials\nowns the policy")
d.arrow(280, 205, 360, 205, "policy +\nkeys at egress", C["os"][0], dashed=True, lx=284, ly=150, size=13)

# Middle: the pod
d.frame(360, 70, 560, 480, "Sandbox pod", "os", 18)
d.box(390, 130, 220, 100, "Agent", "agent", 20, sub="decides what to call\nsends placeholders")
d.box(670, 130, 220, 100, "Supervisor", "os", 18, sub="first process in the pod\nenforces policy, swaps keys")
d.arrow(610, 180, 670, 180, None, C["agent"][0])
d.text(560, 106, "request + placeholder", 12, C["agent"][0])
d.box(390, 290, 500, 100, "Static policy - fixed when the sandbox is created", "k8s", 16,
      sub="filesystem: what the agent may read and write\nLandlock: the kernel enforces it\nprocess: which user the agent runs as")
d.box(390, 420, 500, 90, "Dynamic policy - changeable while it runs", "k8s", 16,
      sub="network: which host:port, with which binaries,\ninspected how - opened one door at a time")

# Right: the doors
d.box(1020, 110, 300, 80, "Model endpoint", "k8s", 17, sub="the real API key is added here")
d.box(1020, 240, 300, 80, "MCP Gateway -> tools", "gw", 17, sub="one front door to every tool")
d.box(1020, 370, 300, 80, "MLflow", "ml", 17, sub="the agent's own traces")
d.arrow(890, 165, 1020, 150, "door 1", C["os"][0], lx=945, ly=122, size=13)
d.arrow(890, 185, 1020, 280, "door 2", C["os"][0], lx=955, ly=262, size=13)
d.arrow(890, 205, 1020, 410, "door 3", C["os"][0], lx=955, ly=400, size=13)

d.box(40, 300, 240, 110, "Nothing else:\nno other host, no other path,\nno credential the agent can read", "note", 14)
d.save(sys.argv[1])
