---
title: "Tools Through One Door"
description: "Deploy the example plant and its three MCP servers, put the MCP Gateway in front of them, close the side door, and let the agent call tools - with no authentication yet."
weight: 15
---

Deploy the example plant and its three MCP servers, put the MCP Gateway in front of them, close the side door, and let the agent call tools - with no authentication yet.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Tools are how an agent acts on the world. The Model Context Protocol (MCP) is the wire format; an MCP *gateway* is a single front door that lists every tool and forwards each call to the right server. This page deploys the example tools, the gateway, and opens the sandbox's second door. The gateway starts out open on purpose - it forwards every call it receives - so that this chapter is about the plumbing alone: one host, one path, one menu of tools, and a sandbox door that leads only there. The identity sections later teach this same gateway to ask who is calling.

A tool call crosses the gateway twice. The agent dials the public listener; a broker behind it decides which server owns the tool and sends the call back through an internal listener, now stamped with the server's and the tool's name; that listener forwards to the server. The two listeners are where the two later questions get asked (is there a token? does it carry the role?). The last step of this chapter closes the side door, so that the gateway is the *only* way a tool can be reached.

![One door to every tool](images/tool-path.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| MCP Gateway operator | 0.7.1 | `MCPGatewayExtension` (the broker), `MCPServerRegistration`. Tech Preview. |
| Gateway API | `data-science-gateway-class` from RHOAI 3.5 | Controller `openshift.io/gateway-controller/v1`, Istio-managed Envoy. |
| MCP lifecycle operator | RHOAI 3.5 | `MCPServer` CRs for the example's servers. |
| Example images | `quay.io/rh-aiservices-bu/{plant-api:0.2.0, mcp-telemetry, mcp-maintenance, mcp-control}:latest` | Set in `examples/hermes/env.sh`. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every expected output below was seen. |

## Prerequisites

* [Platform]({{< relref "agent-security/sandbox/platform" >}}) completed (GatewayClass, `MCPServer` CRD, AdminNetworkPolicy). For the agent steps, [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) too.
* In this shell: `source scripts/env.sh`, `source examples/hermes/env.sh`, and the CLI variant (`source scripts/openshell-via-pod.sh`).

## Installation

### Step 1: The gateway

Four objects: a ConfigMap that sizes the Envoy, the Gateway with its two listeners, the broker, and a NetworkPolicy that lets the operator probe the broker:

```sh
for f in parameters gateway extension broker-netpol; do
  scripts/render.sh manifests/a5-tools/gateway/$f.yaml.tmpl | oc apply -f -
done
scripts/render.sh manifests/a5-tools/network/isolation.yaml.tmpl | oc apply -f -
```

Expected output:

```text
configmap/mcp-gateway-parameters created
gateway.gateway.networking.k8s.io/mcp-gateway created
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway created
networkpolicy.networking.k8s.io/mcp-broker-from-controller created
networkpolicy.networking.k8s.io/allow-ingress-within-namespace created
```

The last object is the namespace's own isolation: default-deny ingress for the workloads, re-allowing pods of the same namespace and the router. It is a different direction from the sandbox policy (what the agent may reach *out* to) and does not replace it.

> [!NOTE]
> **On a cluster that has never run a Gateway, this step is slow.** The controller has to provision the Envoy deployment and its Istio configuration for the first time; on the from-zero run (2026-12-03) `mcp-gateway` took **16 minutes** to reach `Programmed=True`, with no output in the meantime. On a cluster that already runs a Gateway it is under a minute. Nothing is wrong - leave the wait in [Step 3](#step-3-the-gateway-is-open) running. If it has not finished in about 20 minutes, check [Issue 2](#issue-2) (a Service stuck waiting for a load-balancer provider).

### Step 2: The example plant and its MCP servers

```sh
examples/hermes/register-tools.sh
```

The script applies the plant API, one `MCPServer` per server, and for each one an `HTTPRoute` on the internal listener plus an `MCPServerRegistration` that tells the broker the server's tool prefix. Expected output:

```text
deployment.apps/plant-api created
service/plant-api created
mcpserver.mcp.x-k8s.io/telemetry-mcp created
httproute.gateway.networking.k8s.io/telemetry-mcp-route created
mcpserverregistration.mcp.kuadrant.io/telemetry-mcp created
mcpserver.mcp.x-k8s.io/maintenance-mcp created
...
waiting for the MCP servers
mcpserver.mcp.x-k8s.io/telemetry-mcp condition met
mcpserver.mcp.x-k8s.io/maintenance-mcp condition met
mcpserver.mcp.x-k8s.io/control-mcp condition met
waiting for the broker to discover every server's tools
  telemetry-mcp: 6 tools (Ready=True)
  maintenance-mcp: 5 tools (Ready=True)
  control-mcp: 7 tools (Ready=True)
```

For your own servers: anything that answers streamable-HTTP MCP on a Service in the namespace can be registered with `scripts/mcp-register.sh <service> <prefix_> "<hint>"`. The registration's *name* matters later: the broker reports the server as `<namespace>/<name>` and the realm's clients are named the same way.

### Step 3: The gateway is open

Call it from inside the namespace with no token at all. `scripts/mcp-call.sh` is a one-file MCP client that prints the HTTP status of each step:

```sh
scripts/mcp-call.sh list
scripts/mcp-call.sh call telemetry_get_pump_status '{"pump_id":4}'
```

Expected output:

```text
initialize -> HTTP 200
tools/list -> HTTP 200
18 tools
  telemetry_get_pump_status
  ...
initialize -> HTTP 200
tools/call telemetry_get_pump_status -> HTTP 200
{"jsonrpc":"2.0","id":3,"result":{"content":[{"text":"{...\"speed_pct\": 100 ...}","type":"text"}],"isError":false}}
```

> [!NOTE]
> The gateway Service is only reachable inside the cluster. In the Pod variant run the script from the CLI pod (`oc cp scripts/mcp-call.sh "$NS"/<cli-pod>:/work/ && oc exec -n "$NS" <cli-pod> -- bash /work/mcp-call.sh list`); on a workstation, port-forward `svc/mcp-gateway-data-science-gateway-class` to 8080 and pass `-u http://localhost:8080/mcp`.

Anyone in the namespace can list and call every tool. That is the point of this chapter, and the problem the next section solves.

### Step 4: Open the sandbox's second door and give the agent its tools

Render the agent's files for this stage (the gateway as its one MCP server, no token), upload, open the door, restart:

```sh
examples/hermes/prepare-files.sh --stage tools
openshell sandbox upload "$SANDBOX_NAME" out/hermes /sandbox
scripts/sandbox-policy-rules.sh mcp_gateway "$MCP_GATEWAY_HOST" 8080 $AGENT_BINARIES
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
stage tools: SOUL.md config.yaml hermes-env.sh
✓ Upload complete
✓ Policy version 3 loaded (active version: 3)
Hermes is up on 127.0.0.1:8080
```

The restart matters: the agent lists its tools once, at start-up. Now ask about the plant:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'curl -s -m 180 -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "content-type: application/json" \
  -d "{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"What is the status of pump 4? One sentence.\"}]}"'
```

Expected output (the content field):

```text
Pump 4 is running at 100% speed with a vibration level of 6.63 mm/s, which is above the 4.5 mm/s threshold indicating a developing fault.
```

The call shows up at both ends. In the sandbox's audit log, allowed by the rule you named:

```sh
openshell logs "$SANDBOX_NAME" --since 3m --source sandbox | grep "$MCP_GATEWAY_HOST" | grep ALLOWED | tail -1
```

```text
[...] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(862) -> POST http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp [policy:mcp_gateway engine:l7]
```

And in the gateway's Envoy, on the internal hop, with the server's internal hostname:

```sh
oc logs -n "$NS" -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME" --since=3m | grep "mcp.local" | tail -1
```

```text
[2026-12-02T20:17:02.399Z] "POST /mcp HTTP/1.1" 200 - via_upstream - "-" 118 628 97 - "10.129.2.31" "python-httpx/0.28.1" "52f2544b-..." "telemetry-mcp.mcp.local" "10.128.2.26:8080" ...
```

> [!NOTE]
> Ask a different question each time you test. The example agent derives a conversation session from the first user message, so the same question twice continues one session and the second answer may come from history without any tool call. The manual's later demonstrations append a request number to each question for this reason.

### Step 5: Close the side door

So far the AdminNetworkPolicy from the [Platform]({{< relref "agent-security/sandbox/platform" >}}) chapter has had nothing to protect. Watch what it does. From a pod in the namespace (the CLI pod will do), call an MCP server *directly*, bypassing the gateway:

```sh
oc exec -n "$NS" deploy/openshell-cli -- curl -s -o /dev/null -w 'direct telemetry-mcp:8080 -> HTTP %{http_code}\n' -m 5 \
  -X POST -H 'content-type: application/json' -H 'accept: application/json, text/event-stream' \
  --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"x","version":"1"}}}' \
  "http://telemetry-mcp.$NS.svc:8080/mcp"
```

Expected output, with the AdminNetworkPolicy in place:

```text
direct -> blocked (timed out)
```

On the test cluster the same call answered `HTTP 200` before the policy was applied and timed out after it, while `scripts/mcp-call.sh status` through the gateway kept answering `200`. The MCP lifecycle operator's own NetworkPolicy would have allowed the direct call forever (Platform, Issue 2); this is the rule that makes "one door" true.

## Verification

```sh
oc get gateway,mcpgatewayextension,mcpserverregistration -n "$NS"
```

Expected output:

```text
NAME                                            CLASS                        ADDRESS                                                                      PROGRAMMED   AGE
gateway.gateway.networking.k8s.io/mcp-gateway   data-science-gateway-class   mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local   True         8m

NAME                                              READY   AGE
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway   True    8m

NAME                                                    PREFIX         TARGET                  PATH   READY   TOOLS   CATEGORY            CREDENTIALS   AGE
mcpserverregistration.mcp.kuadrant.io/control-mcp       control_       control-mcp-route       /mcp   True    7       ["uncategorised"]                 8m
mcpserverregistration.mcp.kuadrant.io/maintenance-mcp   maintenance_   maintenance-mcp-route   /mcp   True    5       ["uncategorised"]                 8m
mcpserverregistration.mcp.kuadrant.io/telemetry-mcp     telemetry_     telemetry-mcp-route     /mcp   True    6       ["uncategorised"]                 8m
```

Eighteen tools, one gateway, one sandbox door. The agent can act, and anyone else in the namespace can act the same way; nothing yet asks who.

## Issue 1: The broker rejects an extension whose `targetRef.namespace` is left out {#issue-1}

**Issue:** not yet filed; observed on the workshop clusters this manual grew out of and carried into `manifests/a5-tools/gateway/extension.yaml.tmpl` (`docs/upstream-issues/mcp-gateway-extension-targetref-namespace-default.md`).
**Status:** worked around by setting the field.

### Symptoms

`MCPGatewayExtension` reports `invalid: gateway target /mcp-gateway not found`, and every `MCPServerRegistration` says `no valid mcpgatewayextensions configured`.

### Diagnosis

The CRD documents `targetRef.namespace` as optional, defaulting to the extension's namespace. The 0.7.1 controller looks the Gateway up in namespace `""` instead.

### Workaround

Set `spec.targetRef.namespace` explicitly. The template does.

> [!NOTE]
> No cost; one line.

## Issue 2: OpenShift's gateway controller creates a LoadBalancer Service by default {#issue-2}

**Issue:** not yet filed; observed on the workshop clusters and carried into `manifests/a5-tools/gateway/gateway.yaml.tmpl` (`docs/upstream-issues/openshift-gateway-controller-loadbalancer-default.md`).
**Status:** worked around with an annotation.

### Symptoms

The Gateway stays `Programmed=False` indefinitely on a cluster with no load-balancer provider; its Service has a pending external IP.

### Workaround

Annotate the Gateway with `networking.istio.io/service-type: ClusterIP`. The gateway is only ever called from inside the cluster.

> [!NOTE]
> No cost here. A gateway that must be reached from outside would need a Route instead.

## Issue 3: Envoy's default startup window is too short once a policy module is loaded {#issue-3}

**Issue:** not yet filed; observed on the workshop clusters and carried into `manifests/a5-tools/gateway/parameters.yaml.tmpl` (`docs/upstream-issues/kuadrant-wasm-envoy-startup-probe.md`).
**Status:** worked around in the Gateway's parameters ConfigMap.

### Symptoms

After an AuthPolicy is attached (next section), the Envoy pod restarts over and over, killed by its startup probe just before it reports ready.

### Diagnosis

Istio's default startup probe allows about 30 s. With a policy present, Envoy compiles Kuadrant's policy module (about 5 MB) before it reports ready, which took about 28 s at 500m CPU.

### Workaround

`startupProbe.failureThreshold: 180` and a 1 CPU limit on the `istio-proxy` container, through the Gateway's `parametersRef` ConfigMap. Set now, so the next section does not trip over it.

> [!NOTE]
> The cost is a slower detection of an Envoy that is genuinely stuck at start.

## Next step

[The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) sends every turn to MLflow, through the third and last door.
