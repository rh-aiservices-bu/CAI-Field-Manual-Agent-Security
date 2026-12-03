"""Diagram - SPIRE big picture (reference/spiffe-spire-concepts).
One server per trust domain, one agent per node; pods only ever talk to the
agent on their node, through a socket the CSI driver mounts."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "SPIRE big picture: one passport office, a consulate on every node", 26)
d.frame(20, 60, 1180, 620, "Trust domain: spiffe://agentops.lab", "spire")
d.box(470, 110, 280, 110, "SPIRE Server", "spire", 22, sub="CA + signing keys\nregistration entries")
d.box(820, 110, 330, 110, "Controller Manager", "spire", 18, sub="watches ClusterSPIFFEID + pods\n-> creates entries")
d.arrow(820, 165, 752, 165, both=True, color=C["spire"][0])
d.box(60, 110, 330, 110, "OIDC Discovery Provider", "spire", 18, sub="/.well-known/openid-configuration\n/keys (JWKS)")
d.arrow(470, 165, 392, 165, "public keys", C["spire"][0], lx=400, ly=135)
for i, nx in enumerate([60, 450, 840]):
    d.frame(nx, 290, 320, 370, f"Node {i+1}", "k8s")
    d.box(nx + 40, 340, 240, 80, "SPIRE Agent", "spire", 20, sub="DaemonSet pod")
    d.arrow(nx + (60 if i == 2 else 160), 340, 610, 222, "node attestation\n(k8s PSAT)" if i == 0 else None,
            C["spire"][0], dashed=True, lx=nx + 170, ly=250)
    d.box(nx + 40, 445, 240, 40, "Workload API socket (CSI)", "k8s", 14)
    d.arrow(nx + 160, 445, nx + 160, 422, color=C["k8s"][0])
    d.box(nx + 20, 530, 130, 100, "sandbox pod", "os", 16, sub="sa: agentsec-\nopenshell-sandbox")
    d.box(nx + 170, 530, 130, 100, "another pod", "k8s", 16, sub="sa: other")
    d.arrow(nx + 85, 530, nx + 120, 487, color=C["os"][0])
    d.arrow(nx + 235, 530, nx + 200, 487, color=C["k8s"][0])
d.box(1220, 300, 260, 230, "Passport analogy\n\nServer = passport office\nAgent = consulate\nSVID = passport\nSPIFFE ID = your name\nBundle = stamps guards trust",
      "note", 15)
d.save(sys.argv[1])
