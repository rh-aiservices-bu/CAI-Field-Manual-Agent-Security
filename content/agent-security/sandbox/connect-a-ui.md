---
title: "Connect a UI (Optional)"
description: "Point a browser console at the sandboxed agent through a small relay that holds the gateway's client certificate so the console does not have to."
weight: 17
---

Point a browser console at the sandboxed agent through a small relay that holds the gateway's client certificate so the console does not have to.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The CLI is enough to drive the agent, but a browser is nicer for the rest of the manual, especially for seeing a denial the way an operator would. The agent's API was exposed through the OpenShell gateway in [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent#step-6-expose-the-agent" >}}); reaching it needs the gateway's client certificate and the right `Host` header, and a web console should hold neither. So a small nginx, the **agent relay**, holds the certificate and listens on plain HTTP inside the namespace. The console talks to it the way it would talk to any agent: an OpenAI-style chat endpoint at `agent-relay:8787`.

![The console reaches the agent through a relay](images/console-path.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Agent relay | `registry.redhat.io/rhel9/nginx-124`, `manifests/a7-console/agent-relay.yaml.tmpl` | Rendered by `scripts/relay-set-host.sh` with the exposed service's hostname. |
| Example console | `quay.io/rh-aiservices-bu/waterplant-ui:0.2.1` | `examples/hermes/manifests/ui.yaml.tmpl`; any client that speaks the OpenAI chat API works. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every expected output below was seen. |

## Prerequisites

* [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) completed, including `service expose`; [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) for the console to have a plant to show.
* `source scripts/env.sh`, `source examples/hermes/env.sh`.

## Installation

### Step 1: The relay, pointed at the exposed service

`service expose` printed a URL; its hostname is what the OpenShell gateway routes on. Give it to the script, which renders the relay with that `Host` header and the gateway's address, applies it, and adds the NetworkPolicy that lets the relay reach the gateway:

```sh
scripts/relay-set-host.sh default--hermes--openai.openshell.localhost
```

Expected output:

```text
deployment "agent-relay" successfully rolled out
agent-relay.agentsec-agentops.svc:8787 -> default--hermes--openai.openshell.localhost via agentsec-openshell.agentsec-agentops.svc.cluster.local
```

The hostname embeds the sandbox name, so it stays the same when a sandbox is recreated under the same name; re-run `service expose` after a recreate, not this script.

### Step 2: The console

```sh
scripts/render.sh examples/hermes/manifests/ui.yaml.tmpl | oc apply -f -
oc rollout status deploy/water-plant-ui -n "$NS" --timeout=180s
echo "https://$(oc get route water-plant-ui -n "$NS" -o jsonpath='{.spec.host}')"
```

Expected output:

```text
serviceaccount/water-plant-ui created
deployment.apps/water-plant-ui created
service/water-plant-ui created
route.route.openshift.io/water-plant-ui created
deployment "water-plant-ui" successfully rolled out
https://water-plant-ui-agentsec-agentops.apps.ocp.<cluster>.example.com
```

The console reads the plant directly and sends chat to `http://agent-relay.<ns>.svc:8787`. Open the URL in a browser and ask it about pump 4.

## Verification

Any pod in the namespace can now talk to the agent over plain HTTP, with no certificate:

```sh
oc exec -n "$NS" deploy/openshell-cli -- curl -s -m 60 -X POST "http://agent-relay.$NS.svc:8787/v1/chat/completions" \
  -H 'content-type: application/json' \
  -d '{"model":"hermes-agent","messages":[{"role":"user","content":"Reply with the single word pong."}]}'
```

Expected output (abbreviated):

```text
{"id": "chatcmpl-f20ffa47...", "object": "chat.completion", "model": "hermes-agent", "choices": [{"index": 0, "message": {"role": "assistant", "content": "pong"}, "finish_reason": "stop"}], ...}
```

And the console's Route answers:

```sh
curl -sk -o /dev/null -w "console -> HTTP %{http_code}\n" "https://$(oc get route water-plant-ui -n "$NS" -o jsonpath='{.spec.host}')/"
```

```text
console -> HTTP 200
```

> [!NOTE]
> The relay forwards no `Authorization` header and the example agent accepts loopback callers without one. In the namespace's NetworkPolicy the relay is reachable from pods of the same namespace only. Whoever can reach the relay can talk to the agent as the agent; the identity sections make that matter less, since the agent itself can only do what the gateway lets it.

This completes the sandbox section: an agent in a box, a model, eighteen tools through one door, its own traces, and a console. Nothing in the box is a secret.

## Next step

[Gate tools on the user]({{< relref "agent-security/user-permissions" >}}) installs Keycloak and makes the gateway ask the first question: does the human this agent works for have permission for this tool?
