#!/usr/bin/env bash
# mcp-register.sh - put one MCP server behind the gateway.
#
#   source scripts/env.sh
#   scripts/mcp-register.sh <service-name> <prefix_> "<hint for the agent>" [port]
#   scripts/mcp-register.sh telemetry-mcp telemetry_ "Read-only plant telemetry." 8080
#
# Renders manifests/a5-tools/route-and-registration.yaml.tmpl for the server and
# applies it. The service must already exist in $NS and speak streamable-HTTP MCP.
set -euo pipefail
: "${NS:?source scripts/env.sh first}"
[ $# -ge 3 ] || { echo "usage: $0 <service-name> <prefix_> <hint> [port]" >&2; exit 2; }
export MCP_SERVER_NAME=$1 MCP_SERVER_PREFIX=$2 MCP_SERVER_HINT=$3 MCP_SERVER_PORT=${4:-8080}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
envsubst '${NS} ${GATEWAY_NAME} ${MCP_SERVER_NAME} ${MCP_SERVER_PREFIX} ${MCP_SERVER_HINT} ${MCP_SERVER_PORT}' \
  < "$ROOT/manifests/a5-tools/route-and-registration.yaml.tmpl" | oc apply -f -
