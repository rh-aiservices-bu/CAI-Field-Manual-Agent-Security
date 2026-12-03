# Verified provenance

| Path | What |
| --- | --- |
| `mcp-authz-policy.yaml.tmpl` | the intersection policy plus `response.success.headers.x-agent-actor`: the verified chain, written once |
| `accesslog-envoyfilter.yaml.tmpl` | one `AGENT-ACTOR` access-log line and one OTLP span per request, tagged `provenance.*` |
| `collector-config.yaml.tmpl` | OpenTelemetry Collector pipeline: keep authorized `tools/call` spans with an actor, hand them to the stitcher |
| `collector.yaml.tmpl` | ServiceAccount, Role, collector + stitcher Deployment, Service |
| `files/provenance-stitcher.py` | files each gateway span under the agent's own MLflow trace, as a child of its `tool.*` span |

Apply everything with `scripts/provenance-apply.sh`, then `scripts/gateway-rollout.sh`.
Needs `mlflow-service-ca` from the tracing chapter.
