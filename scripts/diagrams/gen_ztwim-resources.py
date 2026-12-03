"""Diagram - ZTWIM resources and what they run (reference/ztwim-resources)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "ZTWIM on OpenShift: the CRs you write -> what the operator runs", 26)
d.frame(20, 60, 380, 640, "You write (all named: cluster)", "plain")
crs = [("ZeroTrustWorkloadIdentityManager", "trustDomain, clusterName"),
       ("SpireServer", "jwtIssuer, TTLs, datastore"),
       ("SpireAgent", "k8sPSAT, socketPath"),
       ("SpiffeCSIDriver", "csi.spiffe.io"),
       ("SpireOIDCDiscoveryProvider", "jwtIssuer, managedRoute"),
       ("ClusterSPIFFEID", "which pods = which ID (default: all)"),
       ("ClusterFederatedTrustDomain", "trust other domains (not used)")]
for i, (n, s) in enumerate(crs):
    d.box(40, 100 + i * 82, 340, 66, f"{i+1 if i < 5 else '+'} {n}", "k8s", 15, sub=s)
d.box(470, 60, 260, 70, "ZTWIM operator", "spire", 20)
d.arrow(400, 95, 468, 95, "reconciles", C["spire"][0], lx=405, ly=70)
d.frame(450, 160, 760, 540, "ns: zero-trust-workload-identity-manager", "spire")
d.box(480, 210, 330, 120, "StatefulSet spire-server", "spire", 17,
      sub="container: spire-server\ncontainer: controller-manager\nPVC (sqlite3)")
d.box(850, 210, 330, 120, "Deployment\nspire-spiffe-oidc-discovery-provider", "spire", 15,
      sub="+ Route spire-oidc.<apps domain>")
d.box(480, 380, 330, 90, "DaemonSet spire-agent", "spire", 17, sub="1 per node")
d.box(850, 380, 330, 90, "DaemonSet spire-spiffe-csi-driver", "spire", 15,
      sub="mounts the agent socket")
d.box(480, 520, 330, 80, "ConfigMap spire-bundle", "spire", 16, sub="trust bundle (CA certs)")
d.arrow(645, 380, 645, 332, both=True, color=C["spire"][0])
d.arrow(812, 425, 848, 425, both=True, color=C["spire"][0])
d.arrow(645, 330, 645, 518, color=C["spire"][0], dashed=True)
d.box(850, 520, 330, 140, "Must match!\nagent.socketPath = csi.agentSocketPath\ncsi.pluginName = oidc.csiDriverName\nserver.jwtIssuer = oidc.jwtIssuer", "note", 14)
d.arrow(380, 590, 478, 260, "entries", C["spire"][0], dashed=True, lx=390, ly=430)
d.box(1260, 200, 260, 140, "Your pod", "os", 18,
      sub="volume: csi.spiffe.io\n(OpenShell mounts it at\n/spiffe-workload-api/\nspire-agent.sock)")
d.arrow(1182, 425, 1300, 342, "socket", C["os"][0], lx=1220, ly=400)
d.box(1260, 420, 260, 120, "Keycloak (and any\nOIDC-aware verifier)", "kc", 16,
      sub="trusts the issuer,\nfetches the JWKS")
d.arrow(1182, 270, 1258, 470, "JWKS", C["kc"][0], lx=1200, ly=330)
d.save(sys.argv[1])
