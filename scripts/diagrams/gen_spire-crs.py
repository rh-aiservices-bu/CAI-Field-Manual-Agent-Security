"""Diagram - what the five ZTWIM cluster CRs run (content/agent-security/agent-identity/spire.md).
Left: the CRs you apply. Right: the workloads the operator creates, and who talks to them."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "Five CRs named 'cluster', and what each one runs", 24)
rows = [
  ("ZeroTrustWorkloadIdentityManager", "trustDomain, clusterName", "the operator itself", "owns the trust domain agentops.lab"),
  ("SpireServer", "jwtIssuer, key type, validities", "spire-server-0 (StatefulSet)", "signs every badge; keeps entries in sqlite"),
  ("SpireAgent", "k8sPSAT node attestation", "spire-agent (DaemonSet, one per node)", "attests pods, hands out badges locally"),
  ("SpiffeCSIDriver", "csi.spiffe.io", "spire-spiffe-csi-driver (DaemonSet)", "mounts the Workload API socket into pods"),
  ("SpireOIDCDiscoveryProvider", "jwtIssuer, managedRoute", "discovery provider + Route spire-oidc.<domain>", "/.well-known/openid-configuration and /keys"),
]
for i, (cr, spec, runs, does) in enumerate(rows):
    y = 70 + i * 100
    d.box(40, y, 360, 76, cr, "spire", 16, sub=spec)
    d.arrow(400, y + 38, 470, y + 38, None, C["spire"][0])
    d.box(470, y, 480, 76, runs, "k8s", 15, sub=does)
d.box(1040, 270, 300, 90, "Any pod with a\ncsi.spiffe.io volume", "os", 16, sub="asks the socket, gets its badge")
d.arrow(950, 308, 1040, 315, None, C["k8s"][0])
d.arrow(950, 408, 1040, 340, None, C["k8s"][0], dashed=True)
d.box(1040, 440, 300, 76, "Keycloak", "kc", 16, sub="fetches /keys to verify badges")
d.arrow(950, 508, 1040, 478, None, C["kc"][0], dashed=True)
d.save(sys.argv[1])
