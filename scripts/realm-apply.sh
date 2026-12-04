#!/usr/bin/env bash
# realm-apply.sh - render and apply the realm (manifests/b2-realm/realm-import.yaml.tmpl).
#
#   source scripts/env.sh
#   export KC_REALM_ADMIN_PASSWORD=... OPERATOR_PASSWORD=...
#   scripts/realm-apply.sh examples/hermes/tools.tsv          # apply
#   scripts/realm-apply.sh examples/hermes/tools.tsv --render # print, do not apply
#
# The tools file lists one "<mcp-server-name><TAB><tool-name>" per line; blank
# lines and # comments are ignored. From it the script builds the per-server
# bearer clients (<ns>/<server>), the tool:<name> roles, the operator's grants
# and the public client's scope mappings. The rendered import is applied
# straight from a pipe and never written to disk.
set -euo pipefail
: "${NS:?source scripts/env.sh first}" "${REALM:?}" "${KC_NAMESPACE:?}" "${TENANT:?}" "${OPERATOR_USER:?}"
: "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}" "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD}"
TOOLS=${1:?usage: $0 <tools.tsv> [--render]}; MODE=${2:-apply}
export KC_CR_NAME="${KC_CR_NAME:-keycloak}" PUBLIC_CLIENT_ID="${PUBLIC_CLIENT_ID:-mcp-gateway}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)

mapfile -t ROWS < <(grep -vE '^[[:space:]]*(#|$)' "$TOOLS")
servers=$(printf '%s\n' "${ROWS[@]}" | cut -f1 | awk '!s[$0]++')
TOOL_ROLES_BLOCK=""; TOOL_CLIENTS_BLOCK=""; OPERATOR_CLIENT_ROLES_BLOCK=""; SCOPE_MAPPINGS_BLOCK=""
for s in $servers; do
  tools=$(printf '%s\n' "${ROWS[@]}" | awk -F'\t' -v s="$s" '$1==s{print $2}')
  TOOL_ROLES_BLOCK+="        \"${NS}/${s}\":"$'\n'
  OPERATOR_CLIENT_ROLES_BLOCK+="          \"${NS}/${s}\":"$'\n'
  SCOPE_MAPPINGS_BLOCK+="      \"${NS}/${s}\":"$'\n'"        - client: ${PUBLIC_CLIENT_ID}"$'\n'"          roles:"$'\n'
  for t in $tools; do
    TOOL_ROLES_BLOCK+="          - name: \"tool:${t}\""$'\n'
    OPERATOR_CLIENT_ROLES_BLOCK+="            - \"tool:${t}\""$'\n'
    SCOPE_MAPPINGS_BLOCK+="            - \"tool:${t}\""$'\n'
  done
  TOOL_CLIENTS_BLOCK+="      # Bearer-only: never issues tokens, exists so tool:* roles have a home named like the broker's x-mcp-servername."$'\n'
  TOOL_CLIENTS_BLOCK+="      - clientId: \"${NS}/${s}\""$'\n'"        name: \"${s}\""$'\n'"        enabled: true"$'\n'"        bearerOnly: true"$'\n'"        publicClient: false"$'\n'"        serviceAccountsEnabled: false"$'\n'"        protocol: openid-connect"$'\n'"        defaultClientScopes: [openid]"$'\n'
done
export TOOL_ROLES_BLOCK TOOL_CLIENTS_BLOCK OPERATOR_CLIENT_ROLES_BLOCK SCOPE_MAPPINGS_BLOCK
render() { envsubst '${REALM} ${KC_NAMESPACE} ${KC_CR_NAME} ${TENANT} ${PUBLIC_CLIENT_ID} ${OPERATOR_USER} ${KC_REALM_ADMIN_PASSWORD} ${OPERATOR_PASSWORD} ${TOOL_ROLES_BLOCK} ${TOOL_CLIENTS_BLOCK} ${OPERATOR_CLIENT_ROLES_BLOCK} ${SCOPE_MAPPINGS_BLOCK}' \
  < "$ROOT/manifests/b2-realm/realm-import.yaml.tmpl" | sed 's/\$\${client_id}/${client_id}/'; }
if [ "$MODE" = --render ]; then render; exit 0; fi
render | oc apply -f -
echo "waiting for the import Job to finish (realm ${REALM})"
for _ in $(seq 1 60); do
  st=$(oc get keycloakrealmimport "$REALM" -n "$KC_NAMESPACE" -o jsonpath='{.status.conditions[?(@.type=="Done")].status}' 2>/dev/null || true)
  [ "$st" = True ] && { echo "realm ${REALM} imported"; exit 0; }
  sleep 5
done
echo "import not Done yet; check: oc get keycloakrealmimport $REALM -n $KC_NAMESPACE -o yaml" >&2; exit 1
