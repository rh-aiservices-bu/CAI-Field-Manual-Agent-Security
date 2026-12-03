"""Diagram - static vs dynamic policy (content/agent-security/sandbox/sandbox-the-agent.md).
Top to bottom: what is decided when, and by whom."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Two kinds of rules: fixed when the sandbox is created, or changeable while it runs", 24)
# Timeline
d.text(60, 70, "sandbox create --policy policy.yaml", 15, C["k8s"][0])
d.arrow(60, 100, 1100, 100, None, C["k8s"][0])
d.text(1110, 90, "time", 14, C["k8s"][0])
d.text(60, 110, "creation", 13, C["k8s"][0]); d.text(620, 110, "running: policy update ... --wait", 13, C["k8s"][0])
# Static column
d.frame(40, 150, 520, 330, "STATIC - locked at creation; change = recreate", "bad", 16)
d.box(70, 200, 460, 70, "filesystem_policy", "k8s", 17, sub="read_only: [/usr, /etc, ...]   read_write: [/sandbox, /tmp]")
d.box(70, 290, 460, 70, "landlock", "k8s", 17, sub="the kernel itself refuses paths outside the lists")
d.box(70, 380, 460, 70, "process", "k8s", 17, sub="run_as_user / run_as_group inside the box")
# Dynamic column
d.frame(600, 150, 520, 330, "DYNAMIC - hot-reloaded, versioned", "os", 16)
d.box(630, 200, 460, 110, "network_policies", "os", 17,
      sub="named rules: host:port, access, protocol, enforcement\nand the binaries allowed to use them\nopened one door at a time")
d.box(630, 340, 460, 110, "network_middlewares", "os", 17, sub="optional per-host transforms (redaction, ...)\nnot used by this manual")
# Who enforces
d.box(40, 520, 520, 60, "enforced by: the supervisor + Linux Landlock, before the agent starts", "note", 14)
d.box(600, 520, 520, 60, "enforced by: the supervisor's egress proxy, on every connection", "note", 14)
d.save(sys.argv[1])
