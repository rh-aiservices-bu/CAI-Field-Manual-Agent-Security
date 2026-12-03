#!/usr/bin/env bash
# kuadrant-restart-if-stuck.sh - clear the Kuadrant start-up race, if it happened.
#
#   scripts/kuadrant-restart-if-stuck.sh            # waits up to 600 s for Kuadrant Ready
#
# The Kuadrant operator checks for its dependencies (Authorino, Limitador
# operators) only at start-up and caches the answer. OLM installs RHCL, Authorino
# and Limitador from ONE InstallPlan, so the pods come up within seconds of each
# other and Kuadrant sometimes looks first. Then every AuthPolicy in every
# namespace is rejected for the life of the pod:
#
#   Accepted=False reason=MissingDependency
#   "[Authorino Operator] is not installed, please restart Kuadrant Operator pod"
#
# A sibling failure: the operator loses a CRD-discovery race, logs "cannot find
# RESTMapping for ... Kind Kuadrant", never creates its Authorino/Limitador CRs,
# and reports LimitadorNotReady instead. Same fix.
#
# The fix is to DELETE THE POD. `oc rollout restart` does not work: the
# Deployment is owned by the CSV and OLM reverts the restartedAt annotation
# within seconds. This script restarts only when (a) the dependency Deployment
# is Available, so a restart cannot just lose the race again, and (b) either the
# reason is MissingDependency or the operator's dependent CRs are missing.
set -uo pipefail
NS="${KUADRANT_NAMESPACE:-kuadrant-system}"
TIMEOUT="${TIMEOUT_SECONDS:-600}"
ATTEMPTS="${ATTEMPTS:-3}"
log()  { echo "[$(date -u +%H:%M:%S)] $*"; }
cond() { oc get kuadrant kuadrant -n "$NS" -o jsonpath="{.status.conditions[?(@.type=='Ready')].$1}" 2>/dev/null; }
deps_missing() {
  [ "$(oc get limitadors.limitador.kuadrant.io,authorinos.operator.authorino.kuadrant.io -n "$NS" --no-headers 2>/dev/null | grep -c . || true)" -lt 2 ]
}

oc get kuadrant kuadrant -n "$NS" >/dev/null 2>&1 || { echo "no Kuadrant/kuadrant in $NS; apply manifests/a2-platform/kuadrant first" >&2; exit 1; }
log "waiting for deploy/authorino-operator to be Available"
oc wait deploy/authorino-operator -n "$NS" --for=condition=Available --timeout=300s >/dev/null \
  || { log "authorino-operator never became Available; a restart would not help. Check the RHCL InstallPlan."; exit 1; }

end=$((SECONDS + TIMEOUT)); restarts=0; next=0; last=unobserved
while [ "$SECONDS" -lt "$end" ]; do
  if [ "$(cond status)" = "True" ]; then log "Kuadrant Ready (restarts: $restarts)"; exit 0; fi
  reason=$(cond reason)
  [ "$reason" = "$last" ] || { log "not Ready (reason=${reason:-none}): $(cond message)"; last=$reason; }
  if { [ "$reason" = "MissingDependency" ] || deps_missing; } && [ "$restarts" -lt "$ATTEMPTS" ] && [ "$SECONDS" -ge "$next" ]; then
    restarts=$((restarts + 1))
    log "deleting the Kuadrant operator pod (attempt $restarts/$ATTEMPTS)"
    oc delete pod -n "$NS" -l app=kuadrant,control-plane=controller-manager --wait=true >/dev/null || { log "could not delete the pod"; exit 1; }
    oc rollout status deploy/kuadrant-operator-controller-manager -n "$NS" --timeout=180s >/dev/null || { log "operator did not come back"; exit 1; }
    next=$((SECONDS + 60))
  fi
  sleep 5
done
log "TIMEOUT: Kuadrant still not Ready (reason=$(cond reason)); see the Platform chapter's issue on this"; exit 1
