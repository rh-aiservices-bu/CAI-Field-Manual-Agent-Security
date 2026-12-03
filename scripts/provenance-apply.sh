#!/usr/bin/env bash
# provenance-apply.sh - apply the Verified Provenance chapter's objects in order.
#
#   source scripts/env.sh
#   scripts/provenance-apply.sh
#
# 1. the collector ConfigMap (collector config + stitcher source) and the
#    collector pod, hashed so a change rolls the pod
# 2. the AuthPolicy that writes x-agent-actor on success
# 3. the EnvoyFilter that logs and traces it
# then scripts/gateway-rollout.sh, because the policy changed.
set -euo pipefail
: "${NS:?source scripts/env.sh first}" "${TENANT:?}" "${GATEWAY_NAME:?}" "${AGENT_SPIFFE_ID:?}" "${MLFLOW_API_URL:?}" "${MLFLOW_EXPERIMENT:?}" "${REALM_ISSUER:?}"
ROOT=$(cd "$(dirname "$0")/.." && pwd); D="$ROOT/manifests/d1-provenance"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
envsubst '${TENANT}' < "$D/collector-config.yaml.tmpl" > "$tmp/collector.yaml"
cp "$D/files/provenance-stitcher.py" "$tmp/"
export PROVENANCE_CONFIG_SUM=$(cat "$tmp/collector.yaml" "$tmp/provenance-stitcher.py" | sha256sum | cut -c1-16)
oc create configmap mcp-provenance-collector-config -n "$NS" --from-file="$tmp/collector.yaml" --from-file="$tmp/provenance-stitcher.py" --dry-run=client -o yaml | oc apply -f -
envsubst '${NS} ${TENANT} ${MLFLOW_API_URL} ${MLFLOW_EXPERIMENT} ${PROVENANCE_CONFIG_SUM}' < "$D/collector.yaml.tmpl" | oc apply -f -
envsubst '${NS} ${GATEWAY_NAME} ${REALM_ISSUER} ${AGENT_SPIFFE_ID}' < "$D/mcp-authz-policy.yaml.tmpl" | oc apply -f -
envsubst '${NS} ${TENANT} ${GATEWAY_NAME}' < "$D/accesslog-envoyfilter.yaml.tmpl" | oc apply -f -
oc rollout status deploy/mcp-provenance-collector -n "$NS" --timeout=300s
echo "now run scripts/gateway-rollout.sh so the changed policy loads into a fresh Envoy"
