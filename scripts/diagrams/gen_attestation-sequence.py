"""Diagram - attestation sequence (reference/spiffe-spire-concepts).
The workload sends nothing to prove itself: the agent asks the kernel and the
kubelet who is on the socket."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Attestation: the workload sends NOTHING to prove itself", 26)
cols = [("Workload\n(pod)", "os", 80), ("SPIRE Agent\n(node)", "spire", 380),
        ("kubelet /\nkernel", "k8s", 680), ("SPIRE Server", "spire", 980),
        ("K8s API\nTokenReview", "k8s", 1280)]
for name, k, x in cols:
    d.box(x, 60, 200, 70, name, k, 18)
    d._base("line", x + 100, 130, 0, 820, "#adb5bd", "transparent",
            points=[[0, 0], [0, 820]], strokeStyle="dashed", strokeWidth=1,
            lastCommittedPoint=None, startBinding=None, endBinding=None,
            startArrowhead=None, endArrowhead=None)
X = {n.split("\n")[0]: x + 100 for n, _, x in cols}
W, A, K, S, T = X["Workload"], X["SPIRE Agent"], X["kubelet /"], X["SPIRE Server"], X["K8s API"]
d.text(60, 150, "NODE ATTESTATION (once per node)", 16, C["spire"][0])
steps = [
    (A, S, "1. here is my projected ServiceAccount token (PSAT)", 190),
    (S, T, "2. is this token real?", 240),
    (T, S, "3. yes: node X, sa spire-agent", 290),
    (S, A, "4. agent SVID + trust bundle + the entries this node may serve", 340),
]
d.text(60, 400, "WORKLOAD ATTESTATION (every request)", 16, C["os"][0])
steps += [
    (W, A, "5. FetchJWTSVID(aud=<realm issuer>) on the socket", 440),
    (A, K, "6. who is PID 4242? (SO_PEERCRED)", 500),
    (K, A, "7. pod default--hermes, ns agentsec-agentops, sa agentsec-openshell-sandbox", 560),
    (A, W, "9. JWT-SVID  sub = spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox", 720),
]
for a, b, lbl, y in steps:
    d.arrow(a, y, b, y, None, "#1e1e1e")
    d.text(min(a, b) + 10, y - 22, lbl, 14)
d.box(A - 90, 610, 380, 70, "8. match selectors against\nregistration entries (ClusterSPIFFEID)", "spire", 14)
d.box(60, 800, 600, 110, "Why you cannot fake it: the agent asks the KERNEL\nwho is on the socket and the KUBELET what that pod is.\nNothing the container says is trusted.", "note", 16)
d.save(sys.argv[1])
