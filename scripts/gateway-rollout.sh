#!/usr/bin/env bash
# gateway-rollout.sh - restart the gateway's Envoy and wait until it answers as policy says.
#
#   source scripts/env.sh
#   scripts/gateway-rollout.sh            # expects 200 with no AuthPolicy, 401 with one
#
# Why a restart at all: Kuadrant loads its policy module into a RUNNING Envoy
# from kuadrant-system, and on OpenShift Gateway Envoy 1.36 that in-place fetch
# failed ("Retry limit exceeded"; fail-closed, every request 503) and a second
# in-place load segfaulted Envoy. An Envoy that STARTS with the policy present
# loads it cleanly. So after any AuthPolicy change: wait for Kuadrant to
# finish, restart the Envoy pod, probe until an unauthenticated initialize
# settles on the expected code three times in a row (three attempts).
#
# The agent's MCP session does not survive this: restart the agent afterwards
# (`openshell sandbox exec --name $SANDBOX_NAME -- start-hermes` for the example).
set -uo pipefail
: "${NS:?source scripts/env.sh first}" "${GATEWAY_NAME:?}" "${MCP_GATEWAY_URL:?}"
log() { echo "[$(date -u +%H:%M:%S)] $*"; }
fail() { log "FAILED: $*"; exit 1; }
wait_until() { local limit=$1 what=$2; shift 2; local end=$((SECONDS+limit)); until "$@"; do [ $SECONDS -ge $end ] && fail "timed out after ${limit}s waiting for $what"; sleep 5; done; }
has_filter() { oc get envoyfilter "kuadrant-auth-$GATEWAY_NAME" -n "$NS" >/dev/null 2>&1; }
no_filter() { ! has_filter; }

POLICIES=$(oc get authpolicy -n "$NS" -o name 2>/dev/null || true)
if [ -n "$POLICIES" ]; then
  EXPECT=401
  for p in $POLICIES; do
    log "waiting for $p to be Enforced"
    oc wait "$p" -n "$NS" --for=condition=Enforced --timeout=300s >/dev/null || {
      log "  Accepted: $(oc get "$p" -n "$NS" -o jsonpath="{.status.conditions[?(@.type=='Accepted')].status} {.status.conditions[?(@.type=='Accepted')].reason}: {.status.conditions[?(@.type=='Accepted')].message}")"
      fail "$p never reported Enforced (MissingDependency? see scripts/kuadrant-restart-if-stuck.sh)"; }
  done
  wait_until 300 "EnvoyFilter kuadrant-auth-$GATEWAY_NAME" has_filter
else
  EXPECT=200
  log "no AuthPolicy in $NS: expecting an open gateway"
  wait_until 180 "Kuadrant to remove EnvoyFilter kuadrant-auth-$GATEWAY_NAME" no_filter
fi
sleep 15   # let istiod pick the change up before the new Envoy asks for config

ROOT=$(cd "$(dirname "$0")" && pwd)
probe() { oc run -n "$NS" mcp-probe-$$ --rm -i --restart=Never --quiet --image=registry.access.redhat.com/ubi9/ubi-minimal:latest -- \
            curl -s -o /dev/null -w '%{http_code}' -m 5 -X POST -H 'content-type: application/json' -H 'accept: application/json, text/event-stream' \
            --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"rollout","version":"1"}}}' "$MCP_GATEWAY_URL" 2>/dev/null | tail -c 3; }
settled() { local good=0 code; for _ in $(seq 1 24); do code=$(probe); code=${code:-000}
  if [ "$code" = "$EXPECT" ]; then good=$((good+1)); [ $good -ge 3 ] && return 0; else good=0; log "  gateway answered $code, want $EXPECT"; fi; sleep 5; done; return 1; }

ok=""
for attempt in 1 2 3; do
  log "restarting the gateway Envoy (attempt $attempt)"
  oc delete pod -n "$NS" -l "gateway.networking.k8s.io/gateway-name=$GATEWAY_NAME" --wait=true >/dev/null || fail "could not delete the gateway pod"
  oc wait -n "$NS" -l "gateway.networking.k8s.io/gateway-name=$GATEWAY_NAME" --for=condition=Ready pod --timeout=300s >/dev/null || log "  pod not Ready yet, probing anyway"
  if settled; then ok=1; break; fi
done
[ -n "$ok" ] || fail "the gateway never settled on HTTP $EXPECT for an unauthenticated initialize"
log "gateway answers an unauthenticated initialize with $EXPECT; restart the agent so it reconnects"
