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
# Prefer the CLI pod's openshell when one exists: a workstation often carries
# another openshell registered to a different gateway, so a child script that
# just calls `openshell` would seed the wrong store (see install.sh:use_openshell).
if [ -n "${NS:-}" ] && oc get deploy/openshell-cli -n "$NS" >/dev/null 2>&1; then
  source "$ROOT/scripts/openshell-via-pod.sh" >/dev/null
elif ! command -v openshell >/dev/null 2>&1; then
  echo "no openshell CLI on PATH and no openshell-cli pod in ${NS:-<NS unset; source scripts/env.sh>}" >&2
  exit 1
fi
# BSD mktemp (macOS) has no --suffix, so name the file inside a temp dir.
tmpd=$(mktemp -d); tmp="$tmpd/${PROFILE_ID}.yaml"; trap 'rm -rf "$tmpd"' EXIT
envsubst '${TOKEN_ENDPOINT} ${REALM_ISSUER} ${MCP_GATEWAY_HOST}' < "$ROOT/profiles/mcp-token-exchange-profile.yaml.tmpl" > "$tmp"
# Detect an earlier import via lint rather than `provider list-profiles`: lint
# fails with "already exists" when the id is taken and passes when it is free,
# which is one call instead of parsing a table. (The earlier `list-profiles`
# grep failed on macOS because `grep -E '\s'` is a GNU extension, not because
# custom profiles are missing from that listing - they are listed, with
# SCOPE=workspace SOURCE=user. Verified on OpenShell 0.0.116.)
# It does depend on that literal message; if a future CLI reworks it, this
# falls through to the error branch and exits rather than silently skipping.
if lint_out=$(openshell provider profile lint --file "$tmp" 2>&1); then
  openshell provider profile import --file "$tmp"
  echo "profile ${PROFILE_ID} imported"
elif printf '%s' "$lint_out" | grep -q "already exists"; then
  echo "profile ${PROFILE_ID} already present"
else
  printf '%s\n' "$lint_out" >&2
  exit 1
fi
tok=$("$ROOT/scripts/kc-token.sh")
# --credential, not --runtime-credentials: for a token_exchange profile the subject credential IS stored.
if openshell provider get "$MCP_PROVIDER" >/dev/null 2>&1; then
  openshell provider update "$MCP_PROVIDER" --credential "operator_token=${tok}"; echo "provider ${MCP_PROVIDER} updated (fresh operator token)"
else
  openshell provider create --name "$MCP_PROVIDER" --type "$PROFILE_ID" --credential "operator_token=${tok}"; echo "provider ${MCP_PROVIDER} created"
fi
openshell provider list
