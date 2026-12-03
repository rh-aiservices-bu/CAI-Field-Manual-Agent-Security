#!/usr/bin/env bash
# preflight.sh - is this workstation and cluster ready for the manual?
#   source scripts/env.sh; scripts/preflight.sh
set -uo pipefail
ok=0; bad=0
pass() { echo "  ok    $*"; ok=$((ok+1)); }
fail() { echo "  MISSING $*"; bad=$((bad+1)); }
echo "tools"
for t in oc helm jq python3 envsubst curl; do command -v "$t" >/dev/null 2>&1 && pass "$t" || fail "$t"; done
command -v openshell >/dev/null 2>&1 && pass "openshell $(openshell --version 2>/dev/null | head -1)" || echo "  note  openshell CLI not on this machine (fine for the Pod variant)"
echo "cluster"
if oc whoami >/dev/null 2>&1; then
  pass "logged in as $(oc whoami) to $(oc whoami --show-server)"
  oc auth can-i create namespaces >/dev/null 2>&1 && pass "cluster-admin-ish (can create namespaces)" || fail "cannot create namespaces: cluster-admin is required"
  v=$(oc get clusterversion version -o jsonpath='{.status.desired.version}' 2>/dev/null); echo "  info  OpenShift $v"
  [ -n "${DOMAIN:-}" ] && pass "apps domain $DOMAIN" || fail "DOMAIN not derived (source scripts/env.sh after logging in)"
  oc get packagemanifests -n openshift-marketplace rhods-operator >/dev/null 2>&1 && pass "redhat-operators catalog reachable" || fail "redhat-operators catalog (rhods-operator not listed)"
  sc=$(oc get storageclass -o jsonpath='{.items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")].metadata.name}'); [ -n "$sc" ] && pass "default StorageClass $sc" || fail "no default StorageClass (SPIRE and Keycloak need PVCs)"
else
  fail "not logged in (oc login ...)"
fi
echo "inputs"
[ -n "${MODEL_BASE_URL:-}" ] && pass "MODEL_BASE_URL $MODEL_BASE_URL" || fail "MODEL_BASE_URL (an OpenAI-compatible /v1 endpoint)"
[ -n "${MODEL_NAME:-}" ] && pass "MODEL_NAME $MODEL_NAME" || fail "MODEL_NAME"
[ -n "${MODEL_API_KEY:-}" ] && pass "MODEL_API_KEY set (not shown)" || fail "MODEL_API_KEY"
[ -n "${AGENT_IMAGE:-}" ] && pass "AGENT_IMAGE $AGENT_IMAGE" || echo "  note  AGENT_IMAGE unset: source an examples/*/env.sh before the sandbox chapter"
echo; echo "$ok ok, $bad missing"; [ $bad -eq 0 ]
