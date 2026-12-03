#!/usr/bin/env bash
# mlflow-sandbox-token.sh - a long-lived MLflow token for the agent.
#
#   source scripts/env.sh
#   export MLFLOW_TOKEN=$(scripts/mlflow-sandbox-token.sh)
#
# A ServiceAccount token for agent-tracing (manifests/a6-tracing/rbac.yaml.tmpl).
# MLflow identifies the caller by it and authorizes with a SelfSubjectAccessReview.
# Long-lived (default 8760h) because the sandbox holds it as a static file; the
# cluster may cap the duration - the token's exp claim is printed to stderr so
# you can see what you actually got.
set -euo pipefail
: "${NS:?source scripts/env.sh first}"
DURATION="${MLFLOW_TOKEN_DURATION:-8760h}"
tok=$(oc create token agent-tracing -n "$NS" --duration="$DURATION")
exp=$(printf '%s' "$tok" | cut -d. -f2 | tr '_-' '/+' | { p=$(cat); printf '%s' "$p"; case $(( ${#p} % 4 )) in 2) printf '==';; 3) printf '=';; esac; } | base64 -d 2>/dev/null | python3 -c 'import sys,json,datetime; print(datetime.datetime.fromtimestamp(json.load(sys.stdin)["exp"], datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))' 2>/dev/null || true)
echo "token for agent-tracing in $NS expires ${exp:-?}" >&2
printf '%s\n' "$tok"
