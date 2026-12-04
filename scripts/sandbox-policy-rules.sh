#!/usr/bin/env bash
# sandbox-policy-rules.sh - open ONE named network door in a sandbox's policy.
#
#   scripts/sandbox-policy-rules.sh <rule-name> <host> <port> [binary...]
#
#   source scripts/env.sh; source examples/hermes/env.sh
#   scripts/sandbox-policy-rules.sh model_endpoint "$MODEL_HOST" 443 $AGENT_BINARIES
#   scripts/sandbox-policy-rules.sh mcp_gateway    "$MCP_GATEWAY_HOST" 8080 $AGENT_BINARIES
#   scripts/sandbox-policy-rules.sh mlflow_tracing "mlflow-relay.${NS}.svc.cluster.local" 8788 $AGENT_BINARIES
#
# A sandbox starts with no outbound network at all. Each call adds one rule to
# the sandbox's network_policies - a dynamic rule, applied live, no restart -
# allowing the named binaries to reach host:port with full HTTP access,
# inspected as REST, enforced. Re-running with the same rule name MERGES into
# the existing rule (more binaries, more endpoints); to change a rule, remove it
# first: openshell policy update <sandbox> --remove-rule <name> --wait. Everything else stays denied and shows up as DENIED in
# `openshell logs <sandbox> --source sandbox`.
#
# Why --binary: without it the rule applies to every process in the sandbox,
# including one an attacker talks the agent into spawning. With it, only the
# agent's own interpreter and entrypoint may use the door.
set -euo pipefail
: "${SANDBOX_NAME:?source scripts/env.sh (and an examples/*/env.sh) first}"
[ $# -ge 3 ] || { echo "usage: $0 <rule-name> <host> <port> [binary...]" >&2; exit 2; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# Prefer the CLI pod's openshell when one exists: a workstation often carries
# another openshell registered to a different gateway, so a child script that
# just calls `openshell` would target the wrong store (see install.sh:use_openshell).
if [ -n "${NS:-}" ] && oc get deploy/openshell-cli -n "$NS" >/dev/null 2>&1; then
  source "$ROOT/scripts/openshell-via-pod.sh" >/dev/null
elif ! command -v openshell >/dev/null 2>&1; then
  echo "no openshell CLI on PATH and no openshell-cli pod in ${NS:-<NS unset; source scripts/env.sh>}" >&2
  exit 1
fi
RULE=$1 HOST=$2 PORT=$3; shift 3
ACCESS="${ACCESS:-full}"; PROTOCOL="${PROTOCOL:-rest}"; ENFORCEMENT="${ENFORCEMENT:-enforce}"
# Re-split the binary list on whitespace: zsh (a common interactive shell) does
# not word-split an unquoted `$AGENT_BINARIES`, so the whole list can arrive as a
# single argument. Binary paths carry no spaces, so this is safe for both shells.
read -r -a BINS <<< "${*:-}" || true
args=(policy update "$SANDBOX_NAME" --rule-name "$RULE" --add-endpoint "${HOST}:${PORT}:${ACCESS}:${PROTOCOL}:${ENFORCEMENT}")
if [ "${#BINS[@]}" -gt 0 ]; then
  for b in "${BINS[@]}"; do args+=(--binary "$b"); done
fi
args+=(--wait)
echo "+ openshell ${args[*]}"
openshell "${args[@]}"
