# The agent's own traces

| File | Creates |
| --- | --- |
| `rbac.yaml.tmpl` | ServiceAccount `agent-tracing` and the Role that lets it create and update MLflow experiments in this workspace |
| `mlflow-relay.yaml.tmpl` | the nginx relay (`mlflow-relay:8788`, plain HTTP in, service-CA-verified HTTPS out) |

Scripts: `scripts/mlflow-sandbox-token.sh` (a long-lived token for `agent-tracing`), `scripts/mlflow-experiment-id.sh` (get-or-create the experiment). The exporter config that goes into the sandbox is the agent's own; the example's is `examples/hermes/files/hermes-otel-config.yaml.tmpl`.
