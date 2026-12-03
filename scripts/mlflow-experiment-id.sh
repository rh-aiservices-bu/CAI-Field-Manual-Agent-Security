#!/usr/bin/env bash
# mlflow-experiment-id.sh - the MLflow experiment the agent's traces land in, created if missing.
#
#   source scripts/env.sh
#   export MLFLOW_EXPERIMENT_ID=$(MLFLOW_TOKEN=$MLFLOW_TOKEN scripts/mlflow-experiment-id.sh)
#
# MLflow's API is reachable only inside the cluster. When MLFLOW_API_URL is not
# reachable from here (a workstation), the lookup runs in a throwaway pod in $NS
# against the relay from manifests/a6-tracing (plain HTTP, in-namespace).
# The REST API lives under /mlflow; only OTLP ingest is at the server root.
set -euo pipefail
: "${NS:?source scripts/env.sh first}" "${MLFLOW_API_URL:?}" "${MLFLOW_EXPERIMENT:?}" "${MLFLOW_TOKEN:?export MLFLOW_TOKEN first}"
if [ -z "${MLFLOW_IN_POD:-}" ] && ! curl -sk --max-time 5 -o /dev/null "${MLFLOW_API_URL}/" 2>/dev/null; then
  exec oc run -n "$NS" "mlflow-exp-$$" --rm -i --restart=Never --quiet --image=registry.access.redhat.com/ubi9/python-311:latest \
    --env="MLFLOW_IN_POD=1" --env="NS=$NS" --env="MLFLOW_API_URL=http://mlflow-relay.${NS}.svc.cluster.local:8788" \
    --env="MLFLOW_EXPERIMENT=$MLFLOW_EXPERIMENT" --env="MLFLOW_TOKEN=$MLFLOW_TOKEN" -- bash -c "$(cat "$0")" | tr -d '\r'
fi
H=(-H "Authorization: Bearer $MLFLOW_TOKEN" -H "X-MLflow-Workspace: $NS")
id=$(curl -sk --max-time 30 "${H[@]}" "${MLFLOW_API_URL}/mlflow/api/2.0/mlflow/experiments/get-by-name?experiment_name=${MLFLOW_EXPERIMENT}" \
     | python3 -c 'import sys,json;print(json.load(sys.stdin).get("experiment",{}).get("experiment_id",""))' 2>/dev/null || true)
if [ -z "$id" ]; then
  id=$(curl -sk --max-time 30 -X POST "${H[@]}" -H "Content-Type: application/json" -d "{\"name\":\"${MLFLOW_EXPERIMENT}\"}" \
       "${MLFLOW_API_URL}/mlflow/api/2.0/mlflow/experiments/create" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("experiment_id",""))' 2>/dev/null || true)
  [ -n "$id" ] && echo "created experiment ${MLFLOW_EXPERIMENT}" >&2
fi
[ -n "$id" ] || { echo "could not get or create experiment ${MLFLOW_EXPERIMENT} at ${MLFLOW_API_URL} (token lacks the Role? wrong workspace?)" >&2; exit 1; }
printf '%s\n' "$id"
