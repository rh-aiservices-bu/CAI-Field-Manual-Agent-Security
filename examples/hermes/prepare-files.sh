#!/usr/bin/env bash
# prepare-files.sh - write the files Hermes is started from, for one stage of the manual.
#
#   source scripts/env.sh; source examples/hermes/env.sh
#   examples/hermes/prepare-files.sh --stage sandbox     # Sandbox the agent: model only
#   examples/hermes/prepare-files.sh --stage tools       # + the MCP Gateway, no token
#   examples/hermes/prepare-files.sh --stage user-token  # + password grant as the operator (needs OPERATOR_PASSWORD)
#   examples/hermes/prepare-files.sh --stage attested    # + OpenShell placeholder, no credential in the box
#   add --tracing to any stage once manifests/a6-tracing is in place (needs MLFLOW_EXPERIMENT_ID, MLFLOW_TOKEN)
#
# Output: $OUT (default ./out/hermes). The LAST path element must be "hermes":
# `sandbox upload` keeps the directory name, and start-hermes reads /sandbox/hermes.
# Copy it into the sandbox with
#   oc cp out/hermes <cli-pod>:/work/hermes   (Pod variant)
#   openshell sandbox upload $SANDBOX_NAME /work/hermes /sandbox
# then started with
#   openshell sandbox exec --name $SANDBOX_NAME -- start-hermes
#
# No real secret is written except API_SERVER_KEY (random, local to the
# sandbox's loopback) and, in --stage user-token only, the operator password -
# which is the point that stage makes.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
STAGE=""; TRACING=0
while [ $# -gt 0 ]; do case "$1" in
  --stage) STAGE=$2; shift 2;; --tracing) TRACING=1; shift;;
  *) echo "unknown arg $1" >&2; exit 2;; esac; done
case "$STAGE" in sandbox|tools|user-token|attested) ;; *) echo "--stage sandbox|tools|user-token|attested" >&2; exit 2;; esac
: "${NS:?source scripts/env.sh first}" "${MODEL_BASE_URL:?set MODEL_BASE_URL}" "${MODEL_NAME:?set MODEL_NAME}"
: "${AGENT_PORT:?source examples/hermes/env.sh}" "${MCP_GATEWAY_URL:?}"
OUT="${OUT:-$PWD/out/hermes}"
FILES_DIR="${AGENT_FILES_DIR:-hermes}"
[ "$(basename "$OUT")" = "$FILES_DIR" ] || { echo "OUT must end in /$FILES_DIR (start-hermes reads /sandbox/$FILES_DIR after upload)" >&2; exit 2; }
rm -rf "$OUT"; mkdir -p "$OUT"

# Literal ${OPENAI_API_KEY} must survive into config.yaml: Hermes expands it inside the sandbox.
export OPENAI_API_KEY_REF='${OPENAI_API_KEY}'
export API_SERVER_KEY="${API_SERVER_KEY:-$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')}"

# MCP block and token source per stage.
export MCP_CLIENT_ID="" MCP_USERNAME="" MCP_PASSWORD="" MCP_TOKEN_URL="" MCP_TOKEN_PLACEHOLDER=""
MCP_AUTH_LINE=""
case "$STAGE" in
  sandbox)
    export MCP_SERVERS_BLOCK="# No tools yet: the MCP Gateway is added in the next chapter."
    export MCP_TOKEN_PLACEHOLDER="no-gate-yet" ;;
  tools)
    export MCP_TOKEN_PLACEHOLDER="no-gate-yet" ;;
  user-token)
    : "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD for --stage user-token}"
    export MCP_CLIENT_ID="${PUBLIC_CLIENT_ID:-mcp-gateway}" MCP_USERNAME="${OPERATOR_USER:-operator}" \
           MCP_PASSWORD="$OPERATOR_PASSWORD" MCP_TOKEN_URL="$TOKEN_ENDPOINT"
    MCP_AUTH_LINE="    auth: oauth" ;;
  attested)
    # The refresher publishes this literal; the supervisor replaces it at egress
    # with the token OpenShell's token_exchange grant minted.
    export MCP_TOKEN_PLACEHOLDER='${MCP_GATEWAY_TOKEN}'
    MCP_AUTH_LINE="    auth: oauth" ;;
esac
if [ "$STAGE" != sandbox ]; then
  export MCP_SERVERS_BLOCK="mcp_servers:
  # One endpoint: the MCP Gateway. Every tool the agent sees is federated by it.
  gateway:
    url: \"${MCP_GATEWAY_URL}\"
    transport: streamable-http
${MCP_AUTH_LINE}
    ssl_verify: false
    enabled: true
    timeout: 120
    connect_timeout: 30"
fi
if [ "$TRACING" = 1 ]; then
  : "${MLFLOW_EXPERIMENT_ID:?run scripts/mlflow-experiment-id.sh}" "${MLFLOW_TOKEN:?run scripts/mlflow-sandbox-token.sh}"
  export PLUGINS_BLOCK="      - hermes_otel"
  envsubst '${NS} ${MLFLOW_EXPERIMENT_ID} ${MLFLOW_TOKEN}' < "$HERE/files/hermes-otel-config.yaml.tmpl" > "$OUT/hermes-otel-config.yaml"
else
  export PLUGINS_BLOCK="      []"
fi
envsubst '${MODEL_NAME} ${MODEL_BASE_URL} ${OPENAI_API_KEY_REF} ${MCP_SERVERS_BLOCK} ${PLUGINS_BLOCK}' \
  < "$HERE/files/config.yaml.tmpl" > "$OUT/config.yaml"
envsubst '${AGENT_PORT} ${API_SERVER_KEY} ${MCP_CLIENT_ID} ${MCP_USERNAME} ${MCP_PASSWORD} ${MCP_TOKEN_URL} ${MCP_TOKEN_PLACEHOLDER}' \
  < "$HERE/files/hermes-env.sh.tmpl" > "$OUT/hermes-env.sh"
cp "$HERE/files/SOUL.md" "$OUT/SOUL.md"
chmod 600 "$OUT"/hermes-env.sh
echo "stage ${STAGE}$( [ "$TRACING" = 1 ] && echo ' + tracing'): $(ls "$OUT" | tr '\n' ' ')"
echo "written to $OUT"
grep -n "api_key" "$OUT/config.yaml" | head -2
