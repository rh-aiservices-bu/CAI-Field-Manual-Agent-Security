#!/usr/bin/env bash
# provenance-chain.sh - one tool call, the gateway's actor line, the nested span in MLflow.
#
#   source scripts/env.sh; source examples/hermes/env.sh; source scripts/openshell-via-pod.sh
#   export MLFLOW_TOKEN=$(scripts/mlflow-sandbox-token.sh)   # or any token with read access to the experiment
#   demo/provenance-chain.sh
#
# Needs: the provenance chapter complete. Reads MLflow through the in-namespace relay from a throwaway pod.
# Status: each step was run by hand on the test cluster; the script as a whole has not.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd); source "$ROOT/demo/_lib.sh"
: "${MLFLOW_TOKEN:?export MLFLOW_TOKEN (scripts/mlflow-sandbox-token.sh)}"
EXP=${MLFLOW_EXPERIMENT_ID:-$(MLFLOW_API_URL="http://mlflow-relay.${NS}.svc.cluster.local:8788" "$ROOT/scripts/mlflow-experiment-id.sh" 2>/dev/null || true)}
T0=$(date -u +%s)

say "1. One question, one tool call."
ask "Use your tools: what is the status of pump 2? One sentence."; pause

say "2. The gateway's own record: the AGENT-ACTOR line on the mcps hop."
sleep 3; actor_lines 90s 1 | sed 's/ \(tool=\|server=\|mcpmethod=\|actor=\|status=\)/\n  \1/g'; pause

say "3. The same facts inside the agent's trace in MLflow."
sleep 20
oc run -n "$NS" "demo-mlflow-$$" --rm -i --restart=Never --quiet --image=registry.access.redhat.com/ubi9/python-311:latest \
  --env="TOK=$MLFLOW_TOKEN" --env="NS=$NS" --env="EXP=$EXP" --env="T0=$T0" -- python3 -c '
import os,json,urllib.request
H={"Authorization":"Bearer "+os.environ["TOK"],"X-MLflow-Workspace":os.environ["NS"],"Content-Type":"application/json"}
B="http://mlflow-relay.%s.svc.cluster.local:8788"%os.environ["NS"]
body={"locations":[{"type":"MLFLOW_EXPERIMENT","mlflow_experiment":{"experiment_id":os.environ["EXP"]}}],"max_results":1,"order_by":["timestamp_ms DESC"],"filter":"attributes.timestamp > %d"%(int(os.environ["T0"])*1000)}
d=json.load(urllib.request.urlopen(urllib.request.Request(B+"/mlflow/api/3.0/mlflow/traces/search",data=json.dumps(body).encode(),headers=H),timeout=30))
for t in d.get("traces",[]):
    i=t.get("trace_info",t); tags=i.get("tags") or {}
    print("trace", i.get("trace_id"), "| provenance.actor:", tags.get("provenance.actor","-")[:200])
    a=json.load(urllib.request.urlopen(urllib.request.Request(B+"/mlflow/ajax-api/2.0/mlflow/get-trace-artifact?request_id="+i["trace_id"],headers=H),timeout=30))
    sp=a.get("spans",[]); byid={s["span_id"]:s for s in sp}
    for s in sp:
        if s["name"].startswith("gateway verified") or s["name"].startswith("tool."):
            print("  span:", s["name"], "| parent:", byid.get(s.get("parent_span_id"),{}).get("name","<root>"))
if not d.get("traces"): print("no trace yet for this turn; wait a few seconds and re-run step 3")' | tr -d '\r'
say "Done. Provenance is written once, by the gateway, and lands inside the agent's own trace."
