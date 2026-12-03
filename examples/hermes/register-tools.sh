#!/usr/bin/env bash
# register-tools.sh - deploy the example's plant and three MCP servers, and put them behind the gateway.
#
#   source scripts/env.sh; source examples/hermes/env.sh
#   examples/hermes/register-tools.sh            # plant-api + MCPServers + routes/registrations
#   examples/hermes/register-tools.sh --servers  # only the MCPServer CRs and plant-api
set -euo pipefail
: "${NS:?source scripts/env.sh and examples/hermes/env.sh first}" "${PLANT_API_IMAGE:?}" "${MCP_IMAGE_REGISTRY:?}" "${MCP_IMAGE_TAG:?}"
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
envsubst '${NS} ${PLANT_API_IMAGE}' < "$HERE/manifests/plant-api.yaml.tmpl" | oc apply -f -
# name | image repository | prefix | hint
while IFS='|' read -r name image prefix hint; do
  export MCP_SERVER_NAME=$name MCP_SERVER_IMAGE=$image
  envsubst '${NS} ${MCP_SERVER_NAME} ${MCP_SERVER_IMAGE} ${MCP_IMAGE_REGISTRY} ${MCP_IMAGE_TAG}' < "$HERE/manifests/mcp-server.yaml.tmpl" | oc apply -f -
  [ "${1:-}" = --servers ] || "$ROOT/scripts/mcp-register.sh" "$name" "$prefix" "$hint" 8080
done <<'LIST'
telemetry-mcp|mcp-telemetry|telemetry_|Read-only plant telemetry: pump status, safety status, water quality, reservoir level, valve positions.
maintenance-mcp|mcp-maintenance|maintenance_|Maintenance history and work orders: search records, get details, list/create/update work orders.
control-mcp|mcp-control|control_|Plant control: set pump speed, start/stop pumps, open/close valves, emergency shutdown.
LIST
echo "waiting for the MCP servers"
for s in $MCP_SERVERS; do oc wait mcpserver/"$s" -n "$NS" --for=condition=Ready --timeout=300s 2>/dev/null || oc rollout status deploy/"$s" -n "$NS" --timeout=300s; done
[ "${1:-}" = --servers ] && exit 0
echo "waiting for the broker to discover every server's tools"
for s in $MCP_SERVERS; do
  for _ in $(seq 1 30); do n=$(oc get mcpserverregistration "$s" -n "$NS" -o jsonpath='{.status.discoveredTools}' 2>/dev/null); [ "${n:-0}" -gt 0 ] 2>/dev/null && break; sleep 5; done
  echo "  $s: ${n:-0} tools (Ready=$(oc get mcpserverregistration "$s" -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'))"
done
