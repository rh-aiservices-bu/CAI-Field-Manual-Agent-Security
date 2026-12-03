# The agent's own traces on ttb76. 2026-12-02T20:17Z

## RBAC and the relay
serviceaccount/agent-tracing created
role.rbac.authorization.k8s.io/agent-tracing-mlflow created
rolebinding.rbac.authorization.k8s.io/agent-tracing-mlflow created
configmap/mlflow-service-ca created
configmap/mlflow-relay created
deployment.apps/mlflow-relay created
service/mlflow-relay created
Waiting for deployment "mlflow-relay" rollout to finish: 0 of 1 updated replicas are available...
deployment "mlflow-relay" successfully rolled out

## a long-lived token for the agent (scripts/mlflow-sandbox-token.sh)
token for agent-tracing in agentsec-agentops expires 2027-12-02T20:17:20Z
token: 1277 chars (not shown)

## the experiment (scripts/mlflow-experiment-id.sh, run in-cluster through the relay)
created experiment agentsec
3
MLFLOW_EXPERIMENT=agentsec -> id 3

## relay health from inside the namespace
relay /healthz -> 200
command terminated with exit code 23
MLflow through the relay (no token) -> 401

## the agent's exporter config, uploaded (stage tools + tracing) 20:18Z
$ examples/hermes/prepare-files.sh --stage tools --tracing
stage tools + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml 
✓ Upload complete
$ scripts/sandbox-policy-rules.sh mlflow_tracing mlflow-relay.$NS.svc.cluster.local 8788 $AGENT_BINARIES
✓ Policy version 7 loaded (active version: 7)
Hermes is up on 127.0.0.1:8080

## one turn
The reservoir level is 61.8% of capacity.

## spans left the box
[1796242731.578] [sandbox] [OCSF ] [ocsf] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(1037) -> POST http://mlflow-relay.agentsec-agentops.svc.cluster.local:8788/v1/traces [policy:mlflow_tracing engine:l7]
[1796242731.634] [sandbox] [OCSF ] [ocsf] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(1037) -> POST http://mlflow-relay.agentsec-agentops.svc.cluster.local:8788/v1/traces [policy:mlflow_tracing engine:opa]
10.129.2.31 - - [02/Dec/2026:20:18:51 +0000] "POST /v1/traces HTTP/1.1" 200 0 "-" "OTel-OTLP-Exporter-Python/1.45.2"

## the trace in MLflow (traces/search through the relay, from a pod in the namespace)
tr-99ab1db744f05c46e8e823b0975dd98e 2026-12-02T20:18:50.113Z 1.458s OK {'service.name': 'hermes-agent'}
traces: 1
