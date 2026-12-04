#!/usr/bin/env bash
# relay-set-host.sh - point the agent relay at the sandbox service OpenShell exposed.
#
#   source scripts/env.sh; source examples/hermes/env.sh
#   openshell service expose "$SANDBOX_NAME" "$AGENT_PORT" openai
#     -> URL: https://default--hermes--openai.openshell.localhost:8080/
#   scripts/relay-set-host.sh default--hermes--openai.openshell.localhost
#
# Renders manifests/a7-console/agent-relay.yaml.tmpl with that host as the Host
# header nginx sends to the OpenShell gateway, and applies it. Re-run after a
# sandbox is recreated (the host embeds the sandbox name, so it rarely changes).
set -euo pipefail
: "${NS:?source scripts/env.sh first}" "${OPENSHELL_RELEASE:?}"
export RELAY_HOST="${1:?usage: $0 <host from 'openshell service expose'>}"
export OPENSHELL_GATEWAY_HOST="${OPENSHELL_RELEASE}.${NS}.svc.cluster.local"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
envsubst '${NS} ${OPENSHELL_RELEASE} ${OPENSHELL_GATEWAY_HOST} ${RELAY_HOST}' < "$ROOT/manifests/a7-console/agent-relay.yaml.tmpl" | oc apply -f -
oc rollout status deploy/agent-relay -n "$NS" --timeout=120s
echo "agent-relay.${NS}.svc:8787 -> ${RELAY_HOST} via ${OPENSHELL_GATEWAY_HOST}"
