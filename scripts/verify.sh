#!/usr/bin/env bash
# verify.sh - is the manual's state on the cluster what the chapters say? Read-only.
#
#   source scripts/env.sh; source examples/<name>/env.sh
#   scripts/verify.sh                     # every section
#   scripts/verify.sh --section identity  # one of: sandbox user identity provenance
#
# One line per check, "ok" or "FAIL", exit 1 if anything failed. Changes
# nothing: it reads objects, probes HTTP endpoints from the CLI pod and, when
# OPERATOR_PASSWORD is in the environment, requests one operator token to look
# at its claims. Checks for a section whose objects are absent report FAIL -
# run that section first, or pass --section for the ones you have done.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SECTIONS=(sandbox user identity provenance)
while [ $# -gt 0 ]; do case "$1" in --section) SECTIONS=("$2"); shift 2;; -h|--help) sed -n '2,12p' "$0"; exit 0;; *) echo "unknown argument $1" >&2; exit 2;; esac; done
: "${NS:?source scripts/env.sh first}" "${OPENSHELL_RELEASE:?}" "${GATEWAY_NAME:?}" "${MCP_GATEWAY_URL:?}"
[ -n "${SANDBOX_NAME:-}" ] || echo "note: no example sourced (SANDBOX_NAME unset); sandbox checks are skipped. For the worked example: source examples/hermes/env.sh"

OK=0; BAD=0
pass() { printf '  ok    %s\n' "$*"; OK=$((OK+1)); }
fail() { printf '  FAIL  %s\n' "$*"; BAD=$((BAD+1)); }
check() { local what=$1; shift; if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi; }
jp() { oc get "$@" 2>/dev/null; }
cond() { oc get "$1" "$2" ${3:+-n "$3"} -o jsonpath="{.status.conditions[?(@.type==\"$4\")].status}" 2>/dev/null | grep -q True; }
ready_deploy() { [ "$(oc get deploy "$1" -n "$NS" -o jsonpath='{.status.readyReplicas}' 2>/dev/null)" -ge 1 ] 2>/dev/null; }
CLI_POD=$(oc get pod -n "$NS" -l app.kubernetes.io/name=openshell-cli --field-selector status.phase=Running -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
in_cli() { [ -n "$CLI_POD" ] && oc exec -n "$NS" "$CLI_POD" -- sh -c "$1" 2>/dev/null; }
# HTTP status of an unauthenticated MCP initialize at the gateway, from the CLI pod (scripts/mcp-call.sh status).
gateway_status() { oc exec -i -n "$NS" "$CLI_POD" -- sh -c 'cat > /tmp/mcp-call.sh' < "$ROOT/scripts/mcp-call.sh" 2>/dev/null; in_cli "MCP_GATEWAY_URL=$MCP_GATEWAY_URL bash /tmp/mcp-call.sh status" | tr -d '\r'; }
# The CLI pod first: a workstation often carries some other openshell version that is not registered with this gateway.
have_openshell() { if [ -n "$CLI_POD" ]; then source "$ROOT/scripts/openshell-via-pod.sh" >/dev/null 2>&1; return 0; fi; command -v openshell >/dev/null 2>&1; }
has_policies() { [ -n "$(oc get authpolicy -n "$NS" -o name 2>/dev/null)" ]; }

sec_sandbox() {
  echo "operators"
  for csv in $(grep -vE '^[[:space:]]*(#|$)' "$ROOT/manifests/a1-operators/pins.txt"); do
    check "CSV $csv Succeeded" bash -c "oc get csv -A -o jsonpath='{range .items[?(@.metadata.name==\"$csv\")]}{.status.phase}{end}' | grep -q Succeeded"
  done
  echo "platform"
  check "DataScienceCluster/default-dsc Ready" cond datasciencecluster default-dsc "" Ready
  check "Kuadrant/kuadrant Ready" cond kuadrant kuadrant kuadrant-system Ready
  check "MLflow/mlflow has a Deployment in $MLFLOW_NAMESPACE" bash -c "oc get deploy -n $MLFLOW_NAMESPACE -o name | grep -q mlflow"
  check "AdminNetworkPolicy agent-security-mcp-servers-gateway-only present" oc get adminnetworkpolicy agent-security-mcp-servers-gateway-only
  echo "openshell"
  check "gateway pod ${OPENSHELL_RELEASE}-0 Ready" oc wait pod/"${OPENSHELL_RELEASE}-0" -n "$NS" --for=condition=Ready --timeout=5s
  check "openshell-cli Deployment Ready" ready_deploy openshell-cli
  if have_openshell; then check "provider $MODEL_PROVIDER in the gateway" bash -c "openshell provider list 2>/dev/null | awk 'NR>1{print \$1}' | grep -qx '$MODEL_PROVIDER'"; else fail "openshell CLI reachable (no CLI on PATH and no CLI pod)"; fi
  if [ -n "${SANDBOX_NAME:-}" ]; then
    echo "sandbox"
    local pod; pod=$(oc get pods -n "$NS" -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    check "sandbox pod ${pod:-<none>} Ready" bash -c "[ -n '$pod' ] && oc wait pod/$pod -n $NS --for=condition=Ready --timeout=5s"
    check "policy of $SANDBOX_NAME has the model_endpoint rule" bash -c "openshell policy get '$SANDBOX_NAME' --full -o json 2>/dev/null | grep -q '\"model_endpoint\"'"
  fi
  echo "tools"
  check "Gateway $GATEWAY_NAME Programmed" cond gateway "$GATEWAY_NAME" "$NS" Programmed
  check "MCPGatewayExtension $GATEWAY_NAME Ready" cond mcpgatewayextension "$GATEWAY_NAME" "$NS" Ready
  local regs; regs=$(oc get mcpserverregistration -n "$NS" -o jsonpath='{.items[*].metadata.name}' 2>/dev/null)
  [ -n "$regs" ] || fail "at least one MCPServerRegistration in $NS"
  for r in $regs; do check "registration $r Ready with $(jp mcpserverregistration "$r" -n "$NS" -o jsonpath='{.status.discoveredTools}') tools" bash -c "oc get mcpserverregistration $r -n $NS -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status} {.status.discoveredTools}' | grep -qE '^True [1-9]'"; done
  local first; first=$(printf '%s\n' $regs | head -1)
  if [ -n "$first" ] && [ -n "$CLI_POD" ]; then
    check "ANP blocks the direct path to $first:8080 from the CLI pod (HTTP 000)" bash -c "[ \"\$(oc exec -n $NS $CLI_POD -- sh -c \"curl -s -o /dev/null -w '%{http_code}' -m 5 http://$first.$NS.svc:8080/mcp\" 2>/dev/null | tr -d '\r')\" = 000 ]"
    local st want=200; has_policies && want=401; st=$(gateway_status)
    check "gateway answers an unauthenticated initialize with $want (got ${st:-none}; $(has_policies && echo 'AuthPolicy present' || echo 'no AuthPolicy'))" [ "$st" = "$want" ]
  fi
  echo "tracing"
  check "mlflow-relay Deployment Ready" ready_deploy mlflow-relay
  check "ServiceAccount agent-tracing with its Role" bash -c "oc get sa agent-tracing -n $NS && oc get rolebinding agent-tracing-mlflow -n $NS"
  if [ -n "${MLFLOW_TOKEN:-}" ]; then
    check "experiment $MLFLOW_EXPERIMENT exists in MLflow (in-cluster lookup)" bash -c "oc run -n $NS verify-mlflow-\$\$ --rm -i --restart=Never --quiet --image=registry.access.redhat.com/ubi9/python-311:latest --env=NS=$NS --env=MLFLOW_API_URL=http://mlflow-relay.$NS.svc.cluster.local:8788 --env=MLFLOW_EXPERIMENT=$MLFLOW_EXPERIMENT --env=MLFLOW_TOKEN=$MLFLOW_TOKEN -- bash -c \"\$(cat $ROOT/scripts/mlflow-experiment-id.sh)\" 2>/dev/null | tr -d '\r' | tail -1 | grep -qE '^[0-9]+\$'"
  else echo "  skip  experiment lookup (MLFLOW_TOKEN not in the environment)"; fi
  echo "console"
  check "agent-relay Deployment Ready" ready_deploy agent-relay
  local host; host=$(oc get route -n "$NS" -o jsonpath='{.items[?(@.spec.to.name=="water-plant-ui")].spec.host}' 2>/dev/null)
  if [ -n "$host" ]; then check "console route https://$host answers 200" bash -c "curl -sk -o /dev/null -w '%{http_code}' -m 15 https://$host/ | grep -q 200"; else echo "  skip  console route (none in $NS)"; fi
}
sec_user() {
  echo "realm"
  check "realm $REALM discovery document" bash -c "curl -sk -o /dev/null -w '%{http_code}' -m 15 $REALM_ISSUER/.well-known/openid-configuration | grep -q 200"
  if [ -n "${OPERATOR_PASSWORD:-}" ]; then
    check "operator token carries resource_access (tool roles)" bash -c "'$ROOT/scripts/kc-token.sh' | '$ROOT/scripts/decode-jwt.sh' | grep -q resource_access"
  else echo "  skip  operator token (OPERATOR_PASSWORD not in the environment)"; fi
  echo "gate"
  for p in mcp-auth-policy mcp-authz-policy; do check "AuthPolicy $p Accepted and Enforced" bash -c "oc get authpolicy $p -n $NS -o jsonpath='{.status.conditions[?(@.type==\"Accepted\")].status}{.status.conditions[?(@.type==\"Enforced\")].status}' | grep -q TrueTrue"; done
  [ -n "$CLI_POD" ] && { local st; st=$(gateway_status); check "gateway answers an unauthenticated initialize with 401 (got ${st:-none})" [ "$st" = 401 ]; }
  check "broker advertises the realm (.well-known/oauth-protected-resource)" bash -c "oc get mcpgatewayextension $GATEWAY_NAME -n $NS -o jsonpath='{.spec.oauthProtectedResource.authorizationServers[0]}' | grep -q '$REALM_ISSUER'"
}
sec_identity() {
  echo "spire"
  for k in zerotrustworkloadidentitymanager spireserver spireagent spiffecsidriver spireoidcdiscoveryprovider; do check "$k/cluster present and Ready" bash -c "oc get $k cluster -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}' | grep -q True"; done
  check "SPIRE OIDC discovery at https://$SPIRE_OIDC_HOST" bash -c "curl -sk -m 15 https://$SPIRE_OIDC_HOST/.well-known/openid-configuration | grep -q jwks_uri"
  check "SPIRE bundle has keys" bash -c "curl -sk -m 15 $SPIRE_BUNDLE_ENDPOINT | grep -q '\"keys\"'"
  echo "identity"
  check "gateway pod mounts csi.spiffe.io" bash -c "oc get pod ${OPENSHELL_RELEASE}-0 -n $NS -o jsonpath='{.spec.volumes[*].csi.driver}' | grep -q csi.spiffe.io"
  if [ -n "${SANDBOX_NAME:-}" ]; then check "sandbox pod mounts csi.spiffe.io" bash -c "oc get pods -n $NS -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{.items[0].spec.volumes[*].csi.driver}' | grep -q csi.spiffe.io"; fi
  if have_openshell; then check "provider $MCP_PROVIDER in the gateway" bash -c "openshell provider list 2>/dev/null | awk 'NR>1{print \$1}' | grep -qx '$MCP_PROVIDER'"; fi
  if [ -n "${KC_REALM_ADMIN_PASSWORD:-}" ]; then
    local tok; tok=$(curl -sk --max-time 30 -X POST "https://${KC_HOST}/realms/${REALM}/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli -d username=admin --data-urlencode "password=${KC_REALM_ADMIN_PASSWORD}" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))' 2>/dev/null)
    local clients; clients=$(curl -sk --max-time 30 -H "Authorization: Bearer $tok" "https://${KC_HOST}/admin/realms/${REALM}/clients" | python3 -c 'import json,sys; print("\n".join(c["clientId"] for c in json.load(sys.stdin)))' 2>/dev/null)
    check "realm has client $BROKER_CLIENT_ID" bash -c "printf '%s\n' \"\$1\" | grep -qx '$BROKER_CLIENT_ID'" _ "$clients"
    check "realm has the agent client $AGENT_SPIFFE_ID" bash -c "printf '%s\n' \"\$1\" | grep -qxF '$AGENT_SPIFFE_ID'" _ "$clients"
  else echo "  skip  realm clients (KC_REALM_ADMIN_PASSWORD not in the environment)"; fi
  check "operator-token-restamp Deployment Ready" ready_deploy operator-token-restamp
  check "operator-token-restamp last log line says re-stamped" bash -c "oc logs -n $NS deploy/operator-token-restamp --tail=1 2>/dev/null | grep -q re-stamped"
  echo "intersection"
  check "mcp-authz-policy requires azp == $AGENT_SPIFFE_ID" bash -c "oc get authpolicy mcp-authz-policy -n $NS -o yaml | grep -qF \"auth.identity.azp == '$AGENT_SPIFFE_ID'\""
  check "role-watch Deployment Ready" ready_deploy role-watch
}
sec_provenance() {
  echo "provenance"
  check "mcp-provenance-collector Ready 2/2" bash -c "[ \"\$(oc get pods -n $NS -l app.kubernetes.io/name=mcp-provenance-collector -o jsonpath='{.items[0].status.containerStatuses[*].ready}')\" = 'true true' ]"
  check "EnvoyFilter mcp-provenance-accesslog present" oc get envoyfilter mcp-provenance-accesslog -n "$NS"
  check "mcp-authz-policy writes x-agent-actor on success" bash -c "oc get authpolicy mcp-authz-policy -n $NS -o yaml | grep -q x-agent-actor"
}

for s in "${SECTIONS[@]}"; do case "$s" in sandbox|user|identity|provenance) "sec_$s";; *) echo "unknown section $s" >&2; exit 2;; esac; done
echo; echo "$OK ok, $BAD failed"; [ "$BAD" -eq 0 ]
