---
title: "The Verified Actor in MLflow"
description: "Stamp each allowed tool call with the verified human and agent, export it as a span, and nest it under the agent's tool span in MLflow."
weight: 41
---

Stamp each allowed tool call with the verified human and agent, export it as a span, and nest it under the agent's tool span in MLflow.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The gateway is the one place that has verified both names on the token. So that is where the record is made, once: when Authorino allows a `tools/call`, it adds a header, `x-agent-actor`, to the request it forwards. The header is a small JSON chain: the subject (the operator) and the agent (the sandbox's SPIFFE ID), plus the token's id.

Three small pieces carry that header to where you can read it. Envoy, the gateway's proxy, writes one access-log line per request with the header in it (the durable copy) and emits one OpenTelemetry span tagged with the same values. An OpenTelemetry collector in the tenant's namespace receives the span, keeps only the ones that are allowed tool calls with an actor, and hands them to a sidecar. That sidecar, the stitcher, waits for the agent's own trace of the same turn to appear in MLflow and files the gateway's span under the matching tool span. The result is one trace per turn: the agent's view of what it did, with the gate's verified view of who did it nested inside.

![From the gateway's decision to MLflow](images/provenance-pipeline.svg)

Why not simpler? Two things were measured and ruled out. Envoy can export spans to MLflow directly, but MLflow wants a bearer token and Envoy's exporter takes only a literal header; a pasted token would freeze at render time and expire mid-afternoon. A process that re-reads the projected token from disk has to sit in between, hence the collector. And the agent's trace and the gateway's cannot be joined at source: the agent emits no W3C trace context and the MCP broker forwards no unknown headers, so the join is done afterwards, by time, hence the stitcher.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Red Hat Connectivity Link / Authorino | 1.4.3 | `response.success.headers` on the AuthPolicy; applied to the upstream request by the Kuadrant wasm-shim (0.14.x). |
| OpenShift gateway Envoy (Istio) | 1.28 | `EnvoyFilter` for the access log format and the OpenTelemetry tracer. |
| OpenTelemetry Collector | `registry.redhat.io/rhosdt/opentelemetry-collector-rhel8` | `otlp` receiver, `filter`, `groupbyattrs`, `otlphttp` exporter. |
| Stitcher | `manifests/d1-provenance/files/provenance-stitcher.py` on `ubi9/python-311` | Standard library only. |
| MLflow | RHOAI 3.5 | `/v1/traces` ingest; `traces/search` and `get-trace-artifact` for the read-back. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every output below was seen. |

## Prerequisites

* [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}): the `mlflow-service-ca` ConfigMap and the agent exporting to MLflow.
* [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) and, for a two-name stamp, [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}).
* `source scripts/env.sh; source examples/hermes/env.sh`, and the Pod-variant wrapper if you use it.

## Installation

### Step 1: Apply the pipeline

One script applies the four objects in order: the collector's ConfigMap and pod (hashed, so a config change rolls the pod), the AuthPolicy with the success header, and the EnvoyFilter.

```sh
scripts/provenance-apply.sh
```

Expected output:

```text
configmap/mcp-provenance-collector-config created
serviceaccount/mcp-provenance-collector created
role.rbac.authorization.k8s.io/mcp-provenance-collector-mlflow created
rolebinding.rbac.authorization.k8s.io/mcp-provenance-collector-mlflow created
deployment.apps/mcp-provenance-collector created
service/mcp-provenance-collector created
authpolicy.kuadrant.io/mcp-authz-policy configured
envoyfilter.networking.istio.io/mcp-provenance-accesslog created
deployment "mcp-provenance-collector" successfully rolled out
now run scripts/gateway-rollout.sh so the changed policy loads into a fresh Envoy
```

The header the policy adds, from `manifests/d1-provenance/mcp-authz-policy.yaml.tmpl`:

```yaml
    response:
      success:
        headers:
          x-agent-actor:
            plain:
              expression: >
                '{"chain":[{"role":"subject","sub":"' +
                (has(auth.identity.preferred_username) ? auth.identity.preferred_username :
                  (has(auth.identity.sub) ? auth.identity.sub : 'anonymous')) +
                '"},{"role":"agent","sub":"' +
                (has(auth.identity.azp) ? auth.identity.azp : 'none') +
                '"}],"jti":"' +
                (has(auth.identity.jti) ? auth.identity.jti : '') + '"}'
```

The `has()` guards are not style: the policy's anonymous rule leaves `auth.identity` empty for protocol traffic, and an unguarded field access is a CEL error that fails the request.

### Step 2: Roll the gateway

```sh
scripts/gateway-rollout.sh
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
oc get pods -n "$NS" -l app.kubernetes.io/name=mcp-provenance-collector
```

Expected output:

```text
[20:45:12] restarting the gateway Envoy (attempt 1)
[20:45:45] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects
Hermes is up on 127.0.0.1:8080
NAME                                        READY   STATUS    RESTARTS   AGE
mcp-provenance-collector-7f46c7cd4f-77ks7   2/2     Running   0          1m
```

## Verification

One turn that calls a tool:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'curl -s -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "content-type: application/json" \
  -d "{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"Use your tools: what is the status of pump 2? One sentence.\"}]}" \
  | jq -r .choices[0].message.content'
```

Expected output:

```text
Pump 2 is running at 85% speed with a bearing temperature of 45.6°C and vibration of 1.97 mm/s, within safe limits.
```

### The durable record: the access log

A tool call crosses the gateway's Envoy twice: once on the public `mcp` listener, where there is no tool name yet, and once on the internal `mcps` listener, where the broker has stamped the tool and the policy has added the actor. Read the second one.

```sh
oc logs -n "$NS" -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME" --since=2m | grep '^AGENT-ACTOR' | grep 'mcp.local' | grep 'tools/call' | tail -1
```

Expected output (one line, wrapped here):

```text
AGENT-ACTOR ts=2026-12-02T20:46:06.113Z reqid=1d896006-1115-9400-9257-bf64391355bd authority=telemetry-mcp.mcp.local path=/mcp
  tool=get_pump_status server=agentsec-agentops/telemetry-mcp mcpmethod=tools/call
  actor={"chain":[{"role":"subject","sub":"operator"},{"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],"jti":"ntrtte:1dbf7587-8ac3-a9c1-3d88-847a1401d563"}
  status=200 dur=60
```

Two things to read off it. The agent is named by its SPIFFE ID; no agent code wrote that, the gate did. And `jti` is **not** a per-call identifier: the supervisor caches the exchanged token for five minutes, so every call in that window carries the same `jti`. It identifies the token. The per-call key is `reqid`, Envoy's `x-request-id`, which is also the `request id` in Authorino's log.

### The span, inside the agent's trace

```sh
oc logs -n "$NS" deploy/mcp-provenance-collector -c stitcher --since=2m
```

Expected output:

```text
2026-12-02T20:46:06.800415+00:00 stitcher: attached 1, orphaned 0, pending 0
```

Now the trace itself. MLflow's API is in-cluster; the relay from the tracing chapter reaches it, and the token you minted there authenticates. From a pod in the namespace (or with `MLFLOW_API_URL` port-forwarded):

```sh
MLFLOW_TOKEN=$(cat out/mlflow-token)   # from the tracing chapter
curl -s -H "Authorization: Bearer $MLFLOW_TOKEN" -H "X-MLflow-Workspace: $NS" -H 'Content-Type: application/json' \
  "http://mlflow-relay.${NS}.svc.cluster.local:8788/mlflow/api/3.0/mlflow/traces/search" \
  -d "{\"locations\":[{\"type\":\"MLFLOW_EXPERIMENT\",\"mlflow_experiment\":{\"experiment_id\":\"$MLFLOW_EXPERIMENT_ID\"}}],\"max_results\":1,\"order_by\":[\"timestamp_ms DESC\"]}" \
  | jq -r '.traces[0].trace_info | [.trace_id, .tags["service.name"], .tags["provenance.actor"]] | @tsv'
```

Expected output:

```text
tr-18518b23066612ac97e167144914febb	hermes-agent	{"chain":[{"role":"subject","sub":"operator"},{"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],"jti":"ntrtte:1..."}
```

The trace is the **agent's** (`service.name: hermes-agent`), and it now carries the gate's actor as a searchable tag. Its spans:

```sh
curl -s -H "Authorization: Bearer $MLFLOW_TOKEN" -H "X-MLflow-Workspace: $NS" \
  "http://mlflow-relay.${NS}.svc.cluster.local:8788/mlflow/ajax-api/2.0/mlflow/get-trace-artifact?request_id=tr-18518b23066612ac97e167144914febb" \
  | jq -r '.spans as $s | $s[] | select(.name | test("^(tool\\.|gateway verified)")) | [.name, ($s[] | select(.span_id == .parent_span_id) | .name) // "<root>"] | @tsv'
```

Expected output:

```text
tool.mcp_gateway_telemetry_get_pump_status	llm.qwen3-235b-a22b
gateway verified: get_pump_status	tool.mcp_gateway_telemetry_get_pump_status
```

In the MLflow UI (RHOAI dashboard, Develop and train, MLflow, experiment `agentsec`) the same tree reads top to bottom: the model's turn, the agent's tool call, and under it `gateway verified: get_pump_status` with `provenance.actor`, `provenance.tool`, `provenance.server` and `provenance.mcp_method` as attributes.

What is deliberately not there: protocol traffic (`initialize`, `tools/list`) never reaches the `mcps` listener, so it has no line and no span; the public hop's span is dropped by the collector because it carries no tool and no actor; and a span whose turn never appears in MLflow is emitted as its own trace after five minutes rather than lost, with `service.name: provenance-unmatched`.

## Issue 1: The Kuadrant wasm-shim fails the request on unsupported success-response fields {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/kuadrant-wasm-shim-okhttpresponse-unsupported-fields.md)).
**Status:** Avoided; the policy uses only `response.success.headers`.

### Symptoms

Every request through the gateway is refused, and the Envoy log says `Unsupported field in OkHttpResponse`.

### Diagnosis

The data plane here is the Kuadrant wasm-shim, not native Envoy ext_authz. Its translation of Authorino's success response maps `headers` to request headers (which is why the actor reaches the upstream and the access log at all) and turns `response_headers_to_add`, `headers_to_remove` and the `query_parameters_*` fields into a terminal failure. It does not ignore what it cannot do; it fails closed.

### Workaround

Add nothing to the success block except `headers`. The shipped policy does not.

> [!NOTE]
> Cost: none in this design. The actor can only be a request header, which is what the log and the tracer read anyway.

## Issue 2: The MCP broker forwards no trace context and stamps the tool name on protocol requests {#issue-2}

**Issue:** [Kuadrant/mcp-gateway#575](https://github.com/Kuadrant/mcp-gateway/issues/575) "Trace Context Propagation in MCP" (closed; the hop through the broker was descoped). The second half is not yet filed; documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/mcp-gateway-broker-trace-propagation.md)).
**Status:** Worked around by the stitcher and the collector's filter.

### Symptoms

A `traceparent` or any custom header injected on the public hop is absent on the internal hop, so the gateway's span starts a new trace instead of joining the agent's. And a single tool call produces three gateway spans with the same `x-mcp-toolname`: `initialize`, `notifications/initialized` and `tools/call`.

### Diagnosis

The broker is a vendor image with no HTTP instrumentation; it opens a fresh session to the MCP server per call and stamps `x-mcp-toolname` on all three requests of that session.

### Workaround

The stitcher joins the gateway's span to the agent's trace in two steps, neither of which uses a trace id. First the *trace*: the turn whose window contains the gateway request. Then the *parent span inside it*: the agent's `tool.*` span for that tool name, preferring the one whose start and end bracket this request, so two calls of the same tool in one turn land under the right one. The collector keeps only spans whose `provenance.mcp_method` is `tools/call`, the same predicate the AuthPolicy authorises on.

One ordering trap is why the stitcher waits rather than guessing. MLflow makes a trace searchable, with a partial duration, while the turn is still being written, and its spans arrive in batches with the **root span last** - measured at up to 2.3 seconds after the first children. A gateway span that arrives in that window has no tool span to hang on yet, so the stitcher requeues it and asks again on the next tick, up to `STITCH_UNMATCHED_TIMEOUT_SECONDS`. Attaching immediately instead produced a span with no parent at all, which MLflow files as a *second root* of the trace, permanently - the symptom was the last tool call of a multi-tool turn showing `gateway verified: <tool>` at the top of the tree instead of under its tool span.

> [!NOTE]
> Cost: a post-hoc join, and up to a few seconds between the tool call and the span appearing in the trace. The gateway access log has every call immediately, with distinct `reqid`, either way.

## Next step

The manual's three sections are complete. [Cleanup]({{< relref "agent-security/cleanup" >}}) removes everything in the right order; [Reference]({{< relref "agent-security/reference" >}}) has the concepts from zero; the [experimental chapter]({{< relref "agent-security/experimental/per-tool-tokens" >}}) is where per-tool tokens are being worked on.
