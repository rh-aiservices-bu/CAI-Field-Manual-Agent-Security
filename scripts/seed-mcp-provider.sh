#!/usr/bin/env bash
# seed-mcp-provider.sh - store the operator's token in the gateway behind the token-exchange profile.
#
#   source scripts/env.sh
#   export OPERATOR_PASSWORD=...
#   scripts/seed-mcp-provider.sh        # where `openshell` is registered (CLI pod or workstation)
#
# Imports profiles/mcp-token-exchange-profile.yaml.tmpl (rendered) if the gateway
# lacks it, mints an operator token by the password grant and stores it as the
# broker-only subject credential of provider "$MCP_PROVIDER". A sandbox created
# with `--provider $MCP_PROVIDER` receives a placeholder in MCP_GATEWAY_TOKEN.
#
# `provider profile import` refuses an id that already exists, and `update`
# wants a resource_version from an export, so a CHANGED profile is not
# re-applied: delete the provider and the profile first to force it.
set -euo pipefail
: "${TOKEN_ENDPOINT:?source scripts/env.sh first}" "${REALM_ISSUER:?}" "${MCP_GATEWAY_HOST:?}" "${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD}"
MCP_PROVIDER="${MCP_PROVIDER:-mcp}"; PROFILE_ID=mcp-token-exchange
ROOT=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp --suffix=.yaml); trap 'rm -f "$tmp"' EXIT
envsubst '${TOKEN_ENDPOINT} ${REALM_ISSUER} ${MCP_GATEWAY_HOST}' < "$ROOT/profiles/mcp-token-exchange-profile.yaml.tmpl" > "$tmp"
if openshell provider list-profiles 2>/dev/null | grep -qE "^\s*${PROFILE_ID}\s"; then
  echo "profile ${PROFILE_ID} already present"
else
  openshell provider profile lint --file "$tmp"
  openshell provider profile import --file "$tmp"
  echo "profile ${PROFILE_ID} imported"
fi
tok=$("$ROOT/scripts/kc-token.sh")
# --credential, not --runtime-credentials: for a token_exchange profile the subject credential IS stored.
if openshell provider get "$MCP_PROVIDER" >/dev/null 2>&1; then
  openshell provider update "$MCP_PROVIDER" --credential "operator_token=${tok}"; echo "provider ${MCP_PROVIDER} updated (fresh operator token)"
else
  openshell provider create --name "$MCP_PROVIDER" --type "$PROFILE_ID" --credential "operator_token=${tok}"; echo "provider ${MCP_PROVIDER} created"
fi
openshell provider list
