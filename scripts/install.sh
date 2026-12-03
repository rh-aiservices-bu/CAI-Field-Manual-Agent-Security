#!/usr/bin/env bash
# install.sh - run one section of the manual, step by step, the way the chapters do.
#
#   source scripts/env.sh; source examples/<name>/env.sh
#   export MODEL_API_KEY=...                                   # sandbox section
#   export KC_REALM_ADMIN_PASSWORD=... OPERATOR_PASSWORD=...   # user section and later
#   scripts/install.sh --section sandbox|user|identity|provenance [--from <chapter>] [--dry-run]
#
# Sections and their chapters (--from skips the earlier ones):
#   sandbox     operators platform openshell sandbox tools tracing console
#   user        keycloak realm gate
#   identity    spire attested intersection
#   provenance  provenance
#
# This is the chapters' commands, in the chapters' order, with the same waits
# and nothing else: every step is one of the scripts in scripts/ or a render of
# a manifest in manifests/. Read the chapter when a step fails; the log names it.
#
# Idempotent: every step may be re-run. Cluster singletons (operators, the
# platform CRs, the Keycloak instance, SPIRE) are skipped when they already
# exist - those four were NOT executed on the shared test cluster, where the
# workshop had created them; see docs/validation/README.md.
#
# The agent-specific steps (render the files the agent starts from, upload,
# start, ask it something) run only when an example's env.sh is sourced
# (SANDBOX_NAME and AGENT_IMAGE set). They call the example's prepare-files.sh
# (contract: --stage sandbox|tools|user-token|attested [--tracing], OUT=<dir>),
# start the agent with $AGENT_RESTART_CMD inside the sandbox, and expect an
# OpenAI-compatible chat endpoint on $AGENT_PORT inside the sandbox for the
# proof question (each question carries a request number and, if the example
# sets AGENT_SESSION_HEADER, a fresh session id, so no answer comes from
# history). Optional example variables: AGENT_FILES_DIR (the uploaded
# directory's name, default the example directory's), AGENT_SESSION_HEADER.
# Set EXAMPLE_DIR when more than one example directory exists.
#
# Secrets are never written to disk: MODEL_API_KEY goes into the OpenShell
# gateway's store, the two passwords into the realm import (from a pipe) and
# into the two Kubernetes Secrets the keeper Deployments read.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SECTION=""; FROM=""; DRY_RUN=0
while [ $# -gt 0 ]; do case "$1" in
  --section) SECTION=$2; shift 2;; --from) FROM=$2; shift 2;; --dry-run) DRY_RUN=1; shift;;
  -h|--help) sed -n '2,30p' "$0"; exit 0;; *) echo "unknown argument $1" >&2; exit 2;; esac; done
case "$SECTION" in sandbox|user|identity|provenance) ;; *) echo "--section sandbox|user|identity|provenance is required" >&2; exit 2;; esac
: "${NS:?source scripts/env.sh first}" "${TENANT:?}" "${OPENSHELL_RELEASE:?}" "${ENV_SUBST_VARS:?source scripts/env.sh first}"

log()  { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }
fail() { log "FAILED: $*"; exit 1; }
# run <cmd...>: log it, run it unless --dry-run. runsh <string>: same, through bash -c (pipes).
# A step that fails stops the section: there is no `set -e` here (the waits and
# the `exists` probes depend on non-zero being normal), so every command that is
# meant to change the cluster goes through one of these and says so when it fails.
run()   { log "+ $*"; [ "$DRY_RUN" = 1 ] || "$@" || fail "$*"; }
runsh() { log "+ $1"; [ "$DRY_RUN" = 1 ] || bash -c "$1" || fail "$1"; }
# try <cmd...>: same, but a failure is logged and tolerated (re-runs of steps
# whose object may already exist).
try()   { log "+ $*"; [ "$DRY_RUN" = 1 ] || "$@" || log "  (failed, continuing: $*)"; return 0; }
render_apply() { log "+ scripts/render.sh $1 | oc apply -f -"; [ "$DRY_RUN" = 1 ] || { "$ROOT/scripts/render.sh" "$1" | oc apply -f -; } || fail "render+apply $1"; }
exists() { oc get "$@" >/dev/null 2>&1; }
wait_for() { # wait_for <seconds> <what> <command...>  (polls until the command succeeds)
  local limit=$1 what=$2; shift 2; [ "$DRY_RUN" = 1 ] && { log "  (would wait for $what)"; return 0; }
  local end=$((SECONDS + limit)); until "$@" >/dev/null 2>&1; do [ $SECONDS -ge $end ] && fail "timed out after ${limit}s waiting for $what"; sleep 5; done; log "  $what"; }
rollout() { run oc rollout status "$1" -n "$NS" --timeout="${2:-300s}"; }

# --- the agent (example) -------------------------------------------------------
HAVE_AGENT=0; [ -n "${SANDBOX_NAME:-}" ] && [ -n "${AGENT_IMAGE:-}" ] && HAVE_AGENT=1
if [ "$HAVE_AGENT" = 0 ]; then
  log "no example sourced (SANDBOX_NAME/AGENT_IMAGE unset): agent-specific steps will be skipped."
  log "  to run the worked example: source examples/hermes/env.sh"
fi
if [ -z "${EXAMPLE_DIR:-}" ] && [ "$HAVE_AGENT" = 1 ]; then
  mapfile -t _ex < <(ls -d "$ROOT"/examples/*/prepare-files.sh 2>/dev/null)
  [ ${#_ex[@]} -eq 1 ] && EXAMPLE_DIR=$(dirname "${_ex[0]}")
  [ -n "${EXAMPLE_DIR:-}" ] || fail "set EXAMPLE_DIR to the example directory (several under examples/)"
fi
AGENT_SERVICE_NAME="${AGENT_SERVICE_NAME:-openai}"
AGENT_RESTART_CMD="${AGENT_RESTART_CMD:-}"
OUT_DIR="${OUT_DIR:-$ROOT/out}"

# The OpenShell CLI: on PATH, or in the CLI pod (Pod variant).
use_openshell() {
  # The CLI pod first: a workstation often carries some other openshell version
  # that is not registered with this gateway.
  if exists deploy/openshell-cli -n "$NS"; then source "$ROOT/scripts/openshell-via-pod.sh" >/dev/null; return 0; fi
  command -v openshell >/dev/null 2>&1 && return 0
  [ "$DRY_RUN" = 1 ] && { openshell() { echo "(dry-run) openshell $*"; }; return 0; }
  fail "no openshell CLI on PATH and no openshell-cli pod in $NS yet"
}
# True when the gateway has a provider named $1.
have_provider() { openshell provider list 2>/dev/null | awk 'NR>1{print $1}' | grep -qx "$1"; }
have_sandbox()  { openshell sandbox list 2>/dev/null | grep -qE "(^|[[:space:]])${SANDBOX_NAME}([[:space:]]|$)"; }
sandbox_pod()   { oc get pods -n "$NS" -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{.items[0].metadata.name}' 2>/dev/null; }

tracing_ready() { exists deploy/mlflow-relay -n "$NS"; }
# MLFLOW_TOKEN / MLFLOW_EXPERIMENT_ID for the agent's exporter config; reuse what the environment holds.
mlflow_inputs() {
  [ -n "${MLFLOW_TOKEN:-}" ] || { log "+ MLFLOW_TOKEN=\$(scripts/mlflow-sandbox-token.sh)"; [ "$DRY_RUN" = 1 ] || MLFLOW_TOKEN=$("$ROOT/scripts/mlflow-sandbox-token.sh") || fail "could not mint the MLflow token"; }
  if [ -z "${MLFLOW_EXPERIMENT_ID:-}" ]; then
    # The MLflow API is in-cluster only: resolve the experiment from a throwaway pod, through the relay.
    log "+ oc run (python-311) ... scripts/mlflow-experiment-id.sh   # via http://mlflow-relay.$NS.svc.cluster.local:8788"
    [ "$DRY_RUN" = 1 ] || MLFLOW_EXPERIMENT_ID=$(oc run -n "$NS" "mlflow-exp-$$" --rm -i --restart=Never --quiet \
        --image=registry.access.redhat.com/ubi9/python-311:latest --env="NS=$NS" \
        --env="MLFLOW_API_URL=http://mlflow-relay.$NS.svc.cluster.local:8788" --env="MLFLOW_EXPERIMENT=$MLFLOW_EXPERIMENT" \
        --env="MLFLOW_TOKEN=$MLFLOW_TOKEN" -- bash -c "$(cat "$ROOT/scripts/mlflow-experiment-id.sh")" 2>/dev/null | tr -d '\r' | tail -1)
    [ "$DRY_RUN" = 1 ] || [ -n "$MLFLOW_EXPERIMENT_ID" ] || fail "could not resolve the MLflow experiment"
  fi
  export MLFLOW_TOKEN MLFLOW_EXPERIMENT_ID; log "  MLflow experiment $MLFLOW_EXPERIMENT -> id ${MLFLOW_EXPERIMENT_ID:-?}"
}

# agent_files <stage>: render the files for a stage (tracing added once the relay exists), upload, start.
agent_files() {
  [ "$HAVE_AGENT" = 1 ] || { log "  (no example: skipping agent files, stage $1)"; return 0; }
  local tracing=(); if tracing_ready; then mlflow_inputs; tracing=(--tracing); fi
  # The example's start script reads /sandbox/<AGENT_FILES_DIR>, and `sandbox
  # upload` keeps the directory name; default: the example directory's name.
  local out="$OUT_DIR/${AGENT_FILES_DIR:-$(basename "$EXAMPLE_DIR")}"
  log "+ OUT=$out $EXAMPLE_DIR/prepare-files.sh --stage $1 ${tracing[*]:-}"
  [ "$DRY_RUN" = 1 ] || OUT="$out" "$EXAMPLE_DIR/prepare-files.sh" --stage "$1" "${tracing[@]}" >/dev/null || fail "prepare-files.sh --stage $1"
  run openshell sandbox upload "$SANDBOX_NAME" "$out" /sandbox
  agent_start
}
agent_start() { [ -n "$AGENT_RESTART_CMD" ] || { log "  AGENT_RESTART_CMD unset: start the agent yourself"; return 0; }; run openshell sandbox exec --name "$SANDBOX_NAME" -- $AGENT_RESTART_CMD; }
# agent_ask <question>: one turn against the agent's OpenAI-compatible endpoint inside the sandbox, fresh session.
agent_ask() {
  [ "$HAVE_AGENT" = 1 ] && [ -n "${AGENT_PORT:-}" ] || return 0
  local n q; n=$RANDOM; q="$1 (request $n)"
  log "> $q"; [ "$DRY_RUN" = 1 ] && return 0; sleep 5
  openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c "curl -s -m 240 -X POST http://127.0.0.1:${AGENT_PORT}/v1/chat/completions -H 'content-type: application/json' -H '${AGENT_SESSION_HEADER:-X-Session-Id}: s-$n' -d '{\"model\":\"agent\",\"messages\":[{\"role\":\"user\",\"content\":\"$q\"}]}' | python3 -c 'import sys,json; d=json.load(sys.stdin); print(\"  <\", d[\"choices\"][0][\"message\"][\"content\"])'" 2>&1 | head -5
}
agent_rules() { # the sandbox's network doors, as far as the sections have gone
  [ "$HAVE_AGENT" = 1 ] || return 0; : "${AGENT_BINARIES:?examples env.sh must set AGENT_BINARIES}"
  run "$ROOT/scripts/sandbox-policy-rules.sh" model_endpoint "$MODEL_HOST" 443 $AGENT_BINARIES
  [ "${1:-}" = model-only ] && return 0
  run "$ROOT/scripts/sandbox-policy-rules.sh" mcp_gateway "$MCP_GATEWAY_HOST" 8080 $AGENT_BINARIES
  tracing_ready && run "$ROOT/scripts/sandbox-policy-rules.sh" mlflow_tracing "mlflow-relay.${NS}.svc.cluster.local" 8788 $AGENT_BINARIES
  return 0
}
ensure_credential_secrets() {
  : "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD (any strong value; generate one with: head -c 18 /dev/urandom | base64)}"
  : "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD (any strong value; generate one with: head -c 18 /dev/urandom | base64)}"
  log "+ oc create secret generic operator-credentials / realm-admin-credentials -n $NS (from the environment)"
  [ "$DRY_RUN" = 1 ] && return 0
  oc create secret generic operator-credentials -n "$NS" --from-literal=password="$OPERATOR_PASSWORD" --dry-run=client -o yaml | oc apply -f - >/dev/null
  oc create secret generic realm-admin-credentials -n "$NS" --from-literal=password="$KC_REALM_ADMIN_PASSWORD" --dry-run=client -o yaml | oc apply -f - >/dev/null
}

# =============================================================================
# Section: sandbox
# =============================================================================
ch_operators() {
  log "== Operators (manifests/a1-operators)"
  local missing=0
  for d in agent-sandbox rhoai rhcl-mcp-gateway; do
    local sub ns; sub=$(grep -h '^  name:' "$ROOT"/manifests/a1-operators/$d/subscription-*.yaml | head -1 | awk '{print $2}'); ns=$(awk '/^  name:/{print $2; exit}' "$ROOT/manifests/a1-operators/$d/namespace.yaml")
    if exists sub "$sub" -n "$ns"; then log "  $ns/$sub already present, skipping"; else missing=1; run oc apply -k "$ROOT/manifests/a1-operators/$d"; fi
  done
  [ $missing = 1 ] && run "$ROOT/scripts/approve-installplans.sh" "$ROOT/manifests/a1-operators/pins.txt"
  for csv in $(grep -vE '^[[:space:]]*(#|$)' "$ROOT/manifests/a1-operators/pins.txt"); do
    wait_for 900 "CSV $csv Succeeded" bash -c "oc get csv -A -o jsonpath='{range .items[?(@.metadata.name==\"$csv\")]}{.status.phase}{end}' | grep -q Succeeded"
  done
}
ch_platform() {
  log "== Platform (manifests/a2-platform)"
  if exists datasciencecluster default-dsc; then log "  DataScienceCluster/default-dsc already present, skipping"; else run oc apply -k "$ROOT/manifests/a2-platform/rhoai"; fi
  wait_for 1200 "DataScienceCluster Ready" bash -c "oc get datasciencecluster default-dsc -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}' | grep -q True"
  if exists kuadrant kuadrant -n kuadrant-system; then log "  Kuadrant/kuadrant already present, skipping"; else run oc apply -k "$ROOT/manifests/a2-platform/kuadrant"; fi
  run "$ROOT/scripts/kuadrant-restart-if-stuck.sh"
  if exists mlflow mlflow; then log "  MLflow/mlflow already present, skipping"; else run oc apply -k "$ROOT/manifests/a2-platform/mlflow"; fi
  wait_for 900 "MLflow deployment in $MLFLOW_NAMESPACE" bash -c "oc get deploy -n $MLFLOW_NAMESPACE -o name | grep -q mlflow"
  run oc apply -k "$ROOT/manifests/a2-platform/network"
}
ch_openshell() {
  log "== The OpenShell gateway (manifests/a3-openshell)"
  : "${MODEL_API_KEY:?export MODEL_API_KEY (the model endpoint's key; it goes into the gateway's store, never to disk)}" "${MODEL_BASE_URL:?export MODEL_BASE_URL}"
  render_apply "$ROOT/manifests/a3-openshell/namespace.yaml.tmpl"
  render_apply "$ROOT/manifests/a3-openshell/scc-rolebinding.yaml.tmpl"
  local values=(-f "$ROOT/manifests/a3-openshell/values-openshell.yaml")
  helm get values "$OPENSHELL_RELEASE" -n "$NS" 2>/dev/null | grep -A3 providerTokenGrants | grep -q "enabled: true" && values+=(-f "$ROOT/manifests/c2-identity/values-openshell-spiffe.yaml")
  run helm upgrade --install "$OPENSHELL_RELEASE" "$ROOT/charts/vendor/helm-chart-${OPENSHELL_VERSION}.tgz" -n "$NS" "${values[@]}" --wait --timeout 10m
  render_apply "$ROOT/manifests/a3-openshell/networkpolicies.yaml.tmpl"
  [ -n "${OPENSHELL_CLI_IMAGE:-}" ] || fail "OPENSHELL_CLI_IMAGE unset (the example's env.sh sets it)"
  render_apply "$ROOT/manifests/a3-openshell/cli-pod.yaml.tmpl"; rollout deploy/openshell-cli
  use_openshell; wait_for 120 "gateway answers the CLI" openshell sandbox list
  run "$ROOT/scripts/seed-model-provider.sh"
}
ch_sandbox() {
  log "== Sandbox the agent"
  [ "$HAVE_AGENT" = 1 ] || { log "  no example sourced: nothing to sandbox"; return 0; }
  use_openshell
  if have_sandbox; then log "  sandbox $SANDBOX_NAME already exists"; else
    local providers=(--provider "$MODEL_PROVIDER"); have_provider "$MCP_PROVIDER" && providers+=(--provider "$MCP_PROVIDER")
    run openshell sandbox create --name "$SANDBOX_NAME" --from "$AGENT_IMAGE" --cpu "${SANDBOX_CPU:-2}" --memory "${SANDBOX_MEMORY:-4Gi}" --no-tty --detach "${providers[@]}"
  fi
  wait_for 300 "sandbox pod Ready" bash -c "oc wait pod/\$(oc get pods -n $NS -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{.items[0].metadata.name}') -n $NS --for=condition=Ready --timeout=10s"
  agent_rules model-only
  agent_files sandbox
  agent_ask "Say hello in five words."
  try openshell service expose "$SANDBOX_NAME" "$AGENT_PORT" "$AGENT_SERVICE_NAME"
}
ch_tools() {
  log "== Tools through one door (manifests/a5-tools)"
  for f in parameters gateway extension broker-netpol; do render_apply "$ROOT/manifests/a5-tools/gateway/$f.yaml.tmpl"; done
  render_apply "$ROOT/manifests/a5-tools/network/isolation.yaml.tmpl"
  if [ "$HAVE_AGENT" = 1 ] && [ -x "$EXAMPLE_DIR/register-tools.sh" ]; then run "$EXAMPLE_DIR/register-tools.sh"; else log "  register your MCP servers with scripts/mcp-register.sh <name> <prefix_> <hint>"; fi
  wait_for 300 "Gateway Programmed" bash -c "oc get gateway $GATEWAY_NAME -n $NS -o jsonpath='{.status.conditions[?(@.type==\"Programmed\")].status}' | grep -q True"
  wait_for 300 "MCPGatewayExtension Ready" bash -c "oc get mcpgatewayextension $GATEWAY_NAME -n $NS -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}' | grep -q True"
  for s in $(oc get mcpserverregistration -n "$NS" -o jsonpath='{.items[*].metadata.name}' 2>/dev/null); do
    wait_for 300 "registration $s discovered tools" bash -c "[ \"\$(oc get mcpserverregistration $s -n $NS -o jsonpath='{.status.discoveredTools}')\" -gt 0 ]"
  done
  [ "$HAVE_AGENT" = 1 ] || return 0
  use_openshell; agent_rules; agent_files tools; agent_ask "Use your tools: what is the status of pump 4? One sentence."
}
ch_tracing() {
  log "== The agent's own traces (manifests/a6-tracing)"
  render_apply "$ROOT/manifests/a6-tracing/rbac.yaml.tmpl"; render_apply "$ROOT/manifests/a6-tracing/mlflow-relay.yaml.tmpl"; rollout deploy/mlflow-relay
  [ "$HAVE_AGENT" = 1 ] || return 0
  use_openshell; agent_rules; agent_files tools; agent_ask "What is the reservoir level? One sentence."
}
ch_console() {
  log "== Connect a UI (manifests/a7-console)"
  [ "$HAVE_AGENT" = 1 ] || { log "  no example sourced: expose a sandbox service, then scripts/relay-set-host.sh <host>"; return 0; }
  run "$ROOT/scripts/relay-set-host.sh" "default--${SANDBOX_NAME}--${AGENT_SERVICE_NAME}.openshell.localhost"
  [ -f "$EXAMPLE_DIR/manifests/ui.yaml.tmpl" ] && { render_apply "$EXAMPLE_DIR/manifests/ui.yaml.tmpl"; rollout deploy/water-plant-ui; }
  return 0
}

# =============================================================================
# Section: user
# =============================================================================
ch_keycloak() {
  log "== Keycloak (manifests/b1-keycloak)"
  if exists keycloak keycloak -n "$KC_NAMESPACE"; then
    log "  Keycloak/keycloak already present in $KC_NAMESPACE, skipping the install"
    run "$ROOT/scripts/keycloak-enable-features.sh" keycloak "$KC_NAMESPACE"
    return 0
  fi
  exists sub rhbk-operator -n "$KC_NAMESPACE" || { run oc apply -k "$ROOT/manifests/b1-keycloak/operator"; run "$ROOT/scripts/approve-installplans.sh" "$ROOT/manifests/b1-keycloak/pins.txt"; }
  wait_for 900 "RHBK CSV Succeeded" bash -c "oc get csv -n $KC_NAMESPACE -o jsonpath='{range .items[?(@.spec.displayName==\"Red Hat build of Keycloak Operator\")]}{.status.phase}{end}' | grep -q Succeeded"
  if ! exists secret keycloak-db -n "$KC_NAMESPACE"; then
    log "+ oc create secret generic keycloak-db -n $KC_NAMESPACE (username keycloak, random password, database keycloak)"
    [ "$DRY_RUN" = 1 ] || oc create secret generic keycloak-db -n "$KC_NAMESPACE" --from-literal=username=keycloak --from-literal=password="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)" --from-literal=database=keycloak
  fi
  run oc apply -f "$ROOT/manifests/b1-keycloak/instance/postgresql.yaml"
  render_apply "$ROOT/manifests/b1-keycloak/instance/keycloak.yaml.tmpl"
  wait_for 900 "Keycloak Ready" bash -c "oc get keycloak keycloak -n $KC_NAMESPACE -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}' | grep -q True"
  wait_for 300 "realm discovery over the Route" bash -c "curl -sk -o /dev/null -w '%{http_code}' https://$KC_HOST/realms/master/.well-known/openid-configuration | grep -q 200"
}
ch_realm() {
  log "== The realm (manifests/b2-realm)"
  : "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}" "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD}"
  local tools="${TOOLS_FILE:-${EXAMPLE_DIR:-}/tools.tsv}"; [ -f "$tools" ] || fail "no tools file: set TOOLS_FILE=<server<TAB>tool per line>"
  run "$ROOT/scripts/realm-apply.sh" "$tools"
  ensure_credential_secrets
}
ch_gate() {
  log "== Gate tools on the user (manifests/b3-gate)"
  for f in mcp-auth-policy mcp-authz-policy extension-oauth; do render_apply "$ROOT/manifests/b3-gate/$f.yaml.tmpl"; done
  run "$ROOT/scripts/gateway-rollout.sh"
  [ "$HAVE_AGENT" = 1 ] || return 0
  : "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD}"; use_openshell
  run "$ROOT/scripts/sandbox-policy-rules.sh" keycloak_token "$KC_HOST" 443 $AGENT_BINARIES
  agent_files user-token; agent_ask "Use your tools: what is the reservoir level in percent? One sentence."
}

# =============================================================================
# Section: identity
# =============================================================================
ch_spire() {
  log "== SPIRE (manifests/c1-spire)"
  if exists zerotrustworkloadidentitymanager cluster; then log "  ZTWIM cluster CRs already present, skipping the install"; else
    exists sub openshift-zero-trust-workload-identity-manager -n "$SPIRE_NAMESPACE" || { run oc apply -k "$ROOT/manifests/c1-spire/operator"; run "$ROOT/scripts/approve-installplans.sh" "$ROOT/manifests/c1-spire/pins.txt"; }
    wait_for 900 "ZTWIM CSV Succeeded" bash -c "oc get csv -n $SPIRE_NAMESPACE -o jsonpath='{range .items[?(@.spec.displayName==\"Zero Trust Workload Identity Manager\")]}{.status.phase}{end}' | grep -q Succeeded"
    for f in "$ROOT"/manifests/c1-spire/instance/0*; do render_apply "$f"; done
    wait_for 600 "spire-server-0 Ready" oc wait pod/spire-server-0 -n "$SPIRE_NAMESPACE" --for=condition=Ready --timeout=10s
    wait_for 600 "spire-agent DaemonSet" bash -c "oc rollout status ds/spire-agent -n $SPIRE_NAMESPACE --timeout=10s"
    wait_for 600 "CSI driver DaemonSet" bash -c "oc rollout status ds/spire-spiffe-csi-driver -n $SPIRE_NAMESPACE --timeout=10s"
  fi
  wait_for 300 "OIDC discovery at https://$SPIRE_OIDC_HOST" bash -c "curl -sk -o /dev/null -w '%{http_code}' https://$SPIRE_OIDC_HOST/.well-known/openid-configuration | grep -q 200"
}
ch_attested() {
  log "== Attested identity (manifests/c2-identity)"
  : "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}" "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD}"
  run "$ROOT/scripts/apply-realm-identity.sh"
  run helm upgrade "$OPENSHELL_RELEASE" "$ROOT/charts/vendor/helm-chart-${OPENSHELL_VERSION}.tgz" -n "$NS" -f "$ROOT/manifests/a3-openshell/values-openshell.yaml" -f "$ROOT/manifests/c2-identity/values-openshell-spiffe.yaml" --wait --timeout 10m
  run oc rollout status "statefulset/$OPENSHELL_RELEASE" -n "$NS" --timeout=300s
  use_openshell; wait_for 120 "gateway answers the CLI" openshell sandbox list
  run "$ROOT/scripts/seed-mcp-provider.sh"
  ensure_credential_secrets
  render_apply "$ROOT/manifests/c2-identity/operator-token-restamp.yaml.tmpl"; rollout deploy/operator-token-restamp
  [ "$HAVE_AGENT" = 1 ] || return 0
  # The provider binding and the Workload API volume are built at create time: a
  # sandbox from the sandbox section has neither, so it is recreated once.
  local pod; pod=$(sandbox_pod)
  if [ -n "$pod" ] && oc get pod "$pod" -n "$NS" -o jsonpath='{.spec.volumes[*].csi.driver}' 2>/dev/null | grep -q csi.spiffe.io; then log "  sandbox $SANDBOX_NAME already carries the Workload API"; else
    have_sandbox && run openshell sandbox delete "$SANDBOX_NAME"; [ "$DRY_RUN" = 1 ] || sleep 8
    run openshell sandbox create --name "$SANDBOX_NAME" --from "$AGENT_IMAGE" --cpu "${SANDBOX_CPU:-2}" --memory "${SANDBOX_MEMORY:-4Gi}" --no-tty --detach --provider "$MODEL_PROVIDER" --provider "$MCP_PROVIDER"
    wait_for 300 "sandbox pod Ready" bash -c "oc wait pod/\$(oc get pods -n $NS -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{.items[0].metadata.name}') -n $NS --for=condition=Ready --timeout=10s"
  fi
  agent_rules; agent_files attested; agent_ask "Use your tools: what is the status of pump 4? One sentence."
  try openshell service expose "$SANDBOX_NAME" "$AGENT_PORT" "$AGENT_SERVICE_NAME"
  exists deploy/agent-relay -n "$NS" && run "$ROOT/scripts/relay-set-host.sh" "default--${SANDBOX_NAME}--${AGENT_SERVICE_NAME}.openshell.localhost"
  return 0
}
ch_intersection() {
  log "== Enforce user and agent (manifests/c3-intersection)"
  render_apply "$ROOT/manifests/c3-intersection/mcp-authz-policy.yaml.tmpl"
  run "$ROOT/scripts/gateway-rollout.sh"
  ensure_credential_secrets
  render_apply "$ROOT/manifests/c3-intersection/role-watch.yaml.tmpl"; rollout deploy/role-watch
  [ "$HAVE_AGENT" = 1 ] || return 0
  use_openshell; agent_start; agent_ask "Use your tools: what is the reservoir level in percent? One sentence."
}

# =============================================================================
# Section: provenance
# =============================================================================
ch_provenance() {
  log "== The verified actor in MLflow (manifests/d1-provenance)"
  run "$ROOT/scripts/provenance-apply.sh"
  run "$ROOT/scripts/gateway-rollout.sh"
  [ "$HAVE_AGENT" = 1 ] || return 0
  use_openshell; agent_start; agent_ask "Use your tools: what is the status of pump 2? One sentence."
}

case "$SECTION" in
  sandbox)    CHAPTERS=(operators platform openshell sandbox tools tracing console) ;;
  user)       CHAPTERS=(keycloak realm gate) ;;
  identity)   CHAPTERS=(spire attested intersection) ;;
  provenance) CHAPTERS=(provenance) ;;
esac
if [ -n "$FROM" ]; then
  printf '%s\n' "${CHAPTERS[@]}" | grep -qx "$FROM" || fail "--from $FROM is not a chapter of section $SECTION (${CHAPTERS[*]})"
fi
log "section $SECTION, tenant $TENANT, namespace $NS$([ "$DRY_RUN" = 1 ] && echo ', DRY RUN')"
skip=1; [ -z "$FROM" ] && skip=0
for ch in "${CHAPTERS[@]}"; do
  [ "$ch" = "$FROM" ] && skip=0
  [ $skip = 1 ] && { log "-- $ch (skipped by --from $FROM)"; continue; }
  "ch_$ch" || fail "chapter $ch"
done
log "section $SECTION done. Check it: scripts/verify.sh --section $SECTION"
