#!/usr/bin/env bash
# seed-model-provider.sh - store the model API key in the OpenShell gateway.
#
#   source scripts/env.sh
#   export MODEL_API_KEY=...            # never written to disk by this script
#   scripts/seed-model-provider.sh      # run where `openshell` is registered (CLI pod or workstation)
#
# Imports the model-endpoint profile (profiles/model-endpoint-profile.yaml.tmpl
# with the model host filled in) if the gateway does not have it, then creates
# or updates provider "$MODEL_PROVIDER" of that type. After this the key lives
# in the gateway's encrypted credential store; a sandbox created with
# `--provider $MODEL_PROVIDER` receives a placeholder, not the key.
#
# A provider that already exists with a DIFFERENT type (for example the legacy
# `openai` type, which delivers no credential on 0.0.116) is deleted and
# recreated, because `provider update` cannot change a type. Deletion is refused
# while a sandbox has the provider attached; recreate the sandbox first.
set -euo pipefail
: "${MODEL_BASE_URL:?set MODEL_BASE_URL (https://host/v1)}"
: "${MODEL_API_KEY:?export MODEL_API_KEY}"
MODEL_PROVIDER="${MODEL_PROVIDER:-model}"
PROFILE_ID=model-endpoint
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
MODEL_HOST=${MODEL_BASE_URL#*://}; MODEL_HOST=${MODEL_HOST%%/*}; MODEL_HOST=${MODEL_HOST%%:*}
export MODEL_HOST
# .yaml suffix: `provider profile lint` decides the format from the extension.
# BSD mktemp (macOS) has no --suffix, so name the file inside a temp dir.
tmpd=$(mktemp -d); tmp="$tmpd/${PROFILE_ID}.yaml"; trap 'rm -rf "$tmpd"' EXIT
envsubst '${MODEL_HOST}' < "$ROOT/profiles/model-endpoint-profile.yaml.tmpl" > "$tmp"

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
  echo "profile ${PROFILE_ID} imported (host ${MODEL_HOST})"
elif printf '%s' "$lint_out" | grep -q "already exists"; then
  echo "profile ${PROFILE_ID} already present"
else
  printf '%s\n' "$lint_out" >&2
  exit 1
fi

have_type=$(openshell provider get "$MODEL_PROVIDER" 2>/dev/null | sed -n 's/^ *Type: *//p' | head -1 || true)
if [ -n "$have_type" ] && [ "$have_type" != "$PROFILE_ID" ]; then
  echo "provider ${MODEL_PROVIDER} has type '${have_type}', recreating as ${PROFILE_ID}"
  openshell provider delete "$MODEL_PROVIDER"
  have_type=""
fi
# The key goes in under the profile's env_vars entry (OPENAI_API_KEY), NOT its
# declared credential name (api_key). On OpenShell 0.0.116 the env var injected
# into the sandbox is named after the STORED credential key, so storing this as
# `api_key` injects no OPENAI_API_KEY at all: Hermes' config.yaml keeps the
# literal `${OPENAI_API_KEY}`, the proxy has nothing to substitute, and the
# model endpoint answers
#   HTTP 401 ... Virtual Key expected. Received=${OPENAI_API_KEY}
# Measured both ways on ngzqj 2026-12-04 with the provider holding one key at a
# time. The MCP provider is NOT a counter-example: `operator_token` is a
# token_grant credential, where the supervisor's proxy PLACES the header and no
# env var is involved. Revisit if a later OpenShell keys injection off the
# profile's env_vars mapping instead.
if [ -z "$have_type" ]; then
  openshell provider create --name "$MODEL_PROVIDER" --type "$PROFILE_ID" --credential "OPENAI_API_KEY=${MODEL_API_KEY}"
  echo "provider ${MODEL_PROVIDER} created"
else
  # NOTE: update MERGES credentials; it cannot remove one. A provider seeded
  # with a different key name keeps it, which is why a wrong name can look
  # fixed after a re-run.
  openshell provider update "$MODEL_PROVIDER" --credential "OPENAI_API_KEY=${MODEL_API_KEY}"
  echo "provider ${MODEL_PROVIDER} updated"
fi
openshell provider list
