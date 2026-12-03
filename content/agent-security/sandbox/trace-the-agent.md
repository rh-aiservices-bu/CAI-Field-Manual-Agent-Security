---
title: "The Agent's Own Traces"
description: "Send the agent's traces to MLflow through a relay, and see each turn as a tree of model and tool spans."
weight: 16
---

Send the agent's traces to MLflow through a relay, and see each turn as a tree of model and tool spans.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A trace is the agent's diary of one turn: which model call, which tool, how long, in a tree. MLflow stores and displays them, and it is already running from the Platform chapter. The agent's tracing plugin speaks OpenTelemetry, the standard wire format for traces, so all that is needed is a destination and a door.

The only wrinkle is trust. The sandbox's proxy terminates and re-originates every TLS connection, and its trust store holds the public certificate authorities and nothing else. MLflow's certificate comes from OpenShift's own service CA, so the proxy allows the connection and then fails the handshake. The way around it is a small relay in the namespace: the sandbox posts to it over plain HTTP (an in-cluster path the proxy does allow), and the relay forwards over HTTPS, verifying MLflow against the service CA it has mounted. The agent authenticates to MLflow with a token for a ServiceAccount created for exactly this. At the end of this page you can see everything the agent did, but not yet *who* asked.

![Why the agent's spans take a detour](images/tracing-path.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| MLflow | RHOAI 3.5, `mlflow.redhat-ods-applications.svc.cluster.local:8443` | Kubernetes-auth: every request is a SelfSubjectAccessReview against `experiments.mlflow.kubeflow.org` in the workspace namespace. OTLP ingest at the server root `/v1/traces`; the REST API under `/mlflow/api`. |
| Relay | `registry.redhat.io/rhel9/nginx-124` | `manifests/a6-tracing/mlflow-relay.yaml.tmpl`, Service `mlflow-relay:8788`. |
| Agent tracing plugin | `hermes_otel`, baked into the example image | Configured by `examples/hermes/files/hermes-otel-config.yaml.tmpl`. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every expected output below was seen. |

## Prerequisites

* [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) completed (an agent running in the box); [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) if you want tool spans in the trace.
* In this shell: `source scripts/env.sh`, `source examples/hermes/env.sh`, the CLI variant.

## Installation

### Step 1: Who the agent is to MLflow, and the relay

```sh
scripts/render.sh manifests/a6-tracing/rbac.yaml.tmpl | oc apply -f -
scripts/render.sh manifests/a6-tracing/mlflow-relay.yaml.tmpl | oc apply -f -
oc rollout status deploy/mlflow-relay -n "$NS" --timeout=180s
```

Expected output:

```text
serviceaccount/agent-tracing created
role.rbac.authorization.k8s.io/agent-tracing-mlflow created
rolebinding.rbac.authorization.k8s.io/agent-tracing-mlflow created
configmap/mlflow-service-ca created
configmap/mlflow-relay created
deployment.apps/mlflow-relay created
service/mlflow-relay created
deployment "mlflow-relay" successfully rolled out
```

The Role grants `get`, `list`, `create` and `update` on `experiments` in the group `mlflow.kubeflow.org`. No CRD backs that group and none is needed: MLflow turns each request into an access review and RBAC matches the strings. Creating the experiment is `create`; posting spans is `update`. Without the Role, reads answer 200 and writes 403. The `mlflow-service-ca` ConfigMap is empty in the manifest; OpenShift's service-ca operator fills in the CA certificate the relay verifies MLflow against.

### Step 2: A token and an experiment for the agent

```sh
export MLFLOW_TOKEN=$(scripts/mlflow-sandbox-token.sh)
```

Expected output (on stderr):

```text
token for agent-tracing in agentsec-agentops expires 2027-12-02T20:17:20Z
```

The token is long-lived on purpose: what goes into the sandbox is a static file, and the sandbox has no way to rotate it. The cluster may cap the duration; the script prints the expiry it actually got. Then the experiment, by name, created if missing. The MLflow API is only reachable inside the cluster, so run the lookup from a pod, through the relay:

```sh
export MLFLOW_EXPERIMENT_ID=$(oc run -n "$NS" mlflow-exp --rm -i --restart=Never --quiet \
  --image=registry.access.redhat.com/ubi9/python-311:latest \
  --env="NS=$NS" --env="MLFLOW_API_URL=http://mlflow-relay.$NS.svc.cluster.local:8788" \
  --env="MLFLOW_EXPERIMENT=$MLFLOW_EXPERIMENT" --env="MLFLOW_TOKEN=$MLFLOW_TOKEN" \
  -- bash -c "$(cat scripts/mlflow-experiment-id.sh)" | tr -d '\r' | tail -1)
echo "$MLFLOW_EXPERIMENT -> $MLFLOW_EXPERIMENT_ID"
```

Expected output:

```text
created experiment agentsec
agentsec -> 3
```

### Step 3: The agent's exporter config, and the third door

```sh
examples/hermes/prepare-files.sh --stage tools --tracing
openshell sandbox upload "$SANDBOX_NAME" out/hermes /sandbox
scripts/sandbox-policy-rules.sh mlflow_tracing "mlflow-relay.${NS}.svc.cluster.local" 8788 $AGENT_BINARIES
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
stage tools + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml
✓ Upload complete
✓ Policy version 4 loaded (active version: 4)
Hermes is up on 127.0.0.1:8080
```

`hermes-otel-config.yaml` points the plugin at `http://mlflow-relay.<ns>.svc.cluster.local:8788/v1/traces` with the token and the experiment id as headers. The start script installs the plugin only when that file is present, so a sandbox without it runs untraced. The new rule names the relay, not MLflow: the sandbox never talks to MLflow directly.

### Step 4: One turn

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'curl -s -m 240 -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "content-type: application/json" \
  -d "{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"What is the reservoir level? One sentence.\"}]}"'
```

Expected output (the content field):

```text
The reservoir level is 61.8% of capacity.
```

## Verification

The spans left the box through the door you opened, and the relay forwarded them:

```sh
openshell logs "$SANDBOX_NAME" --since 3m --source sandbox | grep mlflow-relay | grep ALLOWED | tail -1
oc logs -n "$NS" deploy/mlflow-relay --since=3m | grep /v1/traces | tail -1
```

Expected output:

```text
[...] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(1037) -> POST http://mlflow-relay.agentsec-agentops.svc.cluster.local:8788/v1/traces [policy:mlflow_tracing engine:l7]
10.129.2.31 - - [02/Dec/2026:20:18:51 +0000] "POST /v1/traces HTTP/1.1" 200 0 "-" "OTel-OTLP-Exporter-Python/1.45.2"
```

And the trace is in MLflow. From the RHOAI dashboard, open MLflow, experiment `agentsec`, Traces. Or query it from a pod through the relay:

```sh
oc run -n "$NS" mlflow-q --rm -i --restart=Never --quiet --image=registry.access.redhat.com/ubi9/python-311:latest \
  --env="TOK=$MLFLOW_TOKEN" --env="NS=$NS" --env="EXP=$MLFLOW_EXPERIMENT_ID" -- python3 -c '
import os,json,urllib.request
body={"locations":[{"type":"MLFLOW_EXPERIMENT","mlflow_experiment":{"experiment_id":os.environ["EXP"]}}],"max_results":3,"order_by":["timestamp_ms DESC"]}
req=urllib.request.Request("http://mlflow-relay.%s.svc.cluster.local:8788/mlflow/api/3.0/mlflow/traces/search"%os.environ["NS"],data=json.dumps(body).encode(),headers={"Authorization":"Bearer "+os.environ["TOK"],"X-MLflow-Workspace":os.environ["NS"],"Content-Type":"application/json"})
for t in json.load(urllib.request.urlopen(req,timeout=30)).get("traces",[]):
    i=t.get("trace_info",t); print(i["trace_id"], i["request_time"], i["execution_duration"], i["state"], i["tags"].get("service.name"))'
```

Expected output:

```text
tr-99ab1db744f05c46e8e823b0975dd98e 2026-12-02T20:18:50.113Z 1.458s OK hermes-agent
```

One trace per turn, named for the agent, with `llm.*` and `tool.*` spans under one root. The [Verified Provenance]({{< relref "agent-security/provenance/verified-actor" >}}) section will file the gateway's own record inside this same tree.

## Issue 1: The sandbox's egress proxy trusts public certificate authorities only {#issue-1}

**Issue:** not yet filed; reproduced on the workshop clusters this manual grew out of and documented in this guide (`docs/upstream-issues/openshell-egress-proxy-custom-ca.md`).
**Status:** worked around by the relay in `manifests/a6-tracing/mlflow-relay.yaml.tmpl`.

### Symptoms

With a network rule for `mlflow.redhat-ods-applications.svc.cluster.local:8443`, the audit log shows the connection allowed and then failing:

```text
NET:OPEN ALLOWED [policy:mlflow_tracing] ... NET:FAIL
```

and the agent's exporter logs `Failed to export span batch`.

### Diagnosis

The proxy re-originates TLS for `protocol: rest` endpoints and verifies the upstream against its own trust store, which holds public roots only. MLflow's certificate is issued by `openshift-service-serving-signer`. Neither the chart nor the gateway exposes a way to add a CA to that store on 0.0.116.

### Workaround

A plain-HTTP relay inside the namespace that forwards over HTTPS and verifies the service CA itself. The sandbox policy names the relay.

> [!NOTE]
> The cost is one more pod per tenant, and an unencrypted hop inside the namespace between the sandbox and the relay. The namespace's NetworkPolicy keeps that hop in-namespace.

## Issue 2: The tracing plugin warns that MLflow does not resolve, yet spans arrive {#issue-2}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/hermes-otel-dns-precheck-warning.md`).
**Status:** cosmetic; no workaround needed.

### Symptoms

At start, the agent's log says:

```text
[hermes-otel] ⚠ mlflow unreachable at mlflow-relay.agentsec-agentops.svc.cluster.local:8788 (name does not resolve); exports will be retried and dropped when the queue fills
```

The traces nevertheless appear in MLflow.

### Diagnosis

The plugin's pre-check resolves the hostname itself, and the sandbox does not let the agent do DNS lookups; the proxy resolves names on the agent's behalf when the connection is made. The pre-check is wrong about reachability, the exporter is not.

### Status

Ignore the line. Confirm delivery from the relay's log, as in Verification.

## Next step

[Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}}) puts a browser console in front of the sandboxed agent; it is optional. Or go straight to [Gate tools on the user]({{< relref "agent-security/user-permissions" >}}).
