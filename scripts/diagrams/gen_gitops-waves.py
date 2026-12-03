"""Diagram - sync waves and the two kinds of Job (content/agent-security/gitops.md).
Top to bottom in time: waves, with the approver inside the Subscriptions' wave and
the PostSync Jobs after the last wave."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "One Argo CD sync, in order: what each wave applies, and where the two Jobs sit", 24)

# Time axis down the left
d.arrow(80, 80, 80, 640, None, "#5c5f66")
d.text(20, 650, "time", 14, "#5c5f66")

# Wave -2
d.frame(130, 80, 1180, 150, "wave -2: Subscriptions (pinned startingCSV, Manual approval)", "k8s", 17)
d.box(160, 125, 260, 80, "Subscriptions", "k8s", 16, sub="agent-sandbox, RHOAI, RHCL +\nMCP Gateway, RHBK, ZTWIM")
d.box(480, 125, 300, 80, "Sync hook Job: approve-installplans", "note", 15, sub="same wave on purpose: approves only\nplans whose CSVs are all pinned")
d.arrow(420, 165, 480, 165, None, "#5c5f66")
d.box(840, 125, 440, 80, "OLM installs the operators, CRDs appear", "plain", 15, sub="an InstallPlan is not one CSV: RHCL's carries five")
d.arrow(780, 165, 840, 165, None, "#5c5f66")

# Wave 1..5
d.frame(130, 260, 1180, 150, "waves 1-5: the custom resources those operators own", "os", 17)
d.box(160, 305, 300, 80, "SpireServer, DataScienceCluster,\nKuadrant, MLflow, Keycloak", "os", 15)
d.box(520, 305, 360, 80, "annotation: SkipDryRunOnMissingResource", "note", 15, sub="without it the dry run of an unknown kind\nrefuses the WHOLE sync, Subscriptions included")
d.arrow(460, 345, 520, 345, None, "#5c5f66")
d.box(940, 305, 340, 80, "fields the operator writes back", "note", 15, sub="declare them (1h0m0s, connMaxLifetime: 0)\nor use ServerSideApply, or stay OutOfSync")

# Wave 6+
d.frame(130, 440, 1180, 100, "later waves: the tenant - Gateway, routes, registrations, AuthPolicies", "gw", 17)
d.box(160, 480, 1120, 45, "the templated manifests, rendered once into your fork or wrapped in a small Helm chart (Argo CD runs no envsubst)", "gw", 14)

# PostSync
d.frame(130, 570, 1180, 100, "PostSync hooks: the steps that are actions, not objects", "kc", 17)
d.box(160, 610, 520, 45, "realm identity delta (admin API; a KeycloakRealmImport applies once)", "kc", 14)
d.box(720, 610, 560, 45, "gateway rollout (restart Envoy so the policy module loads at start-up)", "kc", 14)

d.save(sys.argv[1])
