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
MODEL_HOST=${MODEL_BASE_URL#*://}; MODEL_HOST=${MODEL_HOST%%/*}; MODEL_HOST=${MODEL_HOST%%:*}
export MODEL_HOST
# .yaml suffix: `provider profile lint` decides the format from the extension.
tmp=$(mktemp --suffix=.yaml); trap 'rm -f "$tmp"' EXIT
envsubst '${MODEL_HOST}' < "$ROOT/profiles/model-endpoint-profile.yaml.tmpl" > "$tmp"

if openshell provider list-profiles 2>/dev/null | grep -qE "^\s*${PROFILE_ID}\s"; then
  echo "profile ${PROFILE_ID} already present"
else
  openshell provider profile lint --file "$tmp"
  openshell provider profile import --file "$tmp"
  echo "profile ${PROFILE_ID} imported (host ${MODEL_HOST})"
fi

have_type=$(openshell provider get "$MODEL_PROVIDER" 2>/dev/null | sed -n 's/^ *Type: *//p' | head -1 || true)
if [ -n "$have_type" ] && [ "$have_type" != "$PROFILE_ID" ]; then
  echo "provider ${MODEL_PROVIDER} has type '${have_type}', recreating as ${PROFILE_ID}"
  openshell provider delete "$MODEL_PROVIDER"
  have_type=""
fi
if [ -z "$have_type" ]; then
  openshell provider create --name "$MODEL_PROVIDER" --type "$PROFILE_ID" --credential "OPENAI_API_KEY=${MODEL_API_KEY}"
  echo "provider ${MODEL_PROVIDER} created"
else
  openshell provider update "$MODEL_PROVIDER" --credential "OPENAI_API_KEY=${MODEL_API_KEY}"
  echo "provider ${MODEL_PROVIDER} updated"
fi
openshell provider list
