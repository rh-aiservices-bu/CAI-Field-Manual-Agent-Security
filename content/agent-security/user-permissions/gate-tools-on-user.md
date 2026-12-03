---
title: "Gate Tools on the User"
description: "Two AuthPolicy objects make the MCP Gateway demand a realm token and check tool:<name> among its roles. No token is 401, a missing role is 403, and the agent calls tools as the operator."
weight: 23
---

Two AuthPolicy objects make the MCP Gateway demand a realm token and check `tool:<name>` among its roles. No token is 401, a missing role is 403, and the agent calls tools as the operator.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Until now the MCP Gateway forwarded every call from anyone. This chapter puts a guard at the door, and the guard asks two questions. The first is asked where the agent connects: *is this a valid token from our realm?* No token, or a forged one, and the answer is 401 before the request reaches anything. The second is asked one hop later, after the gateway's broker has worked out which server the tool lives on and stamped the server's name and the tool's name onto the request: *does the token carry the role `tool:<tool>` under the client named like that server?* If not, 403, with a sentence the agent's client can read. Both questions are answered by Authorino, the policy engine behind Red Hat Connectivity Link, from two small `AuthPolicy` objects; the MCP servers themselves are never involved.

The agent then gets the operator's token the simple way: a password grant from inside the sandbox, refreshed by a small loop, so that by the end you can revoke one role in Keycloak and watch one tool stop working. That the agent holds a human's password is the thing the [identity section]({{< relref "agent-security/agent-identity" >}}) removes.

![One tool call, two questions](images/gate-decision.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Red Hat Connectivity Link | 1.4.3 (Authorino 1.4.3) | `AuthPolicy` v1, CEL predicates. |
| MCP Gateway operator | 0.7.1 (Tech Preview) | Two listeners, `mcp` and `mcps`, on one Gateway. |
| Agent token | password grant as `operator`, 1800 s, refreshed every 300 s | Only in this section. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | All 401/200/403 outcomes below are transcripts. |

## Prerequisites

* [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) completed. This chapter needs the gateway, not the sandbox: any MCP client that can present a token will do for the first half.
* [The realm]({{< relref "agent-security/user-permissions/realm" >}}) completed, with `KC_REALM_ADMIN_PASSWORD` and `OPERATOR_PASSWORD` still exported.
* [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) and [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) if Hermes is your client, for the second half.

## Installation

### Step 1: The two policies, and the broker's metadata

```sh
source scripts/env.sh
for f in mcp-auth-policy mcp-authz-policy extension-oauth; do
  scripts/render.sh manifests/b3-gate/$f.yaml.tmpl | oc apply -f -
done
```

Expected output:

```text
authpolicy.kuadrant.io/mcp-auth-policy created
authpolicy.kuadrant.io/mcp-authz-policy created
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway configured
```

What each one is:

* `mcp-auth-policy` targets the Gateway's `mcp` listener and requires a JWT whose issuer is the realm. Authorino fetches the realm's public keys from its discovery document and verifies the signature itself. Anything under `/.well-known` is left open so an MCP client can discover the authorization server. The 401 body is JSON.
* `mcp-authz-policy` targets the `mcps` listener. Protocol traffic (`initialize`, `tools/list`, pings) carries no tool name and passes anonymously: the public listener already authenticated the caller. A `tools/call` must satisfy one CEL predicate:

  ```text
  ('tool:' + request.headers['x-mcp-toolname']) in resource_access[request.headers['x-mcp-servername']].roles
  ```

  The failure body is JSON on purpose: the agent's MCP client only reads an error body when the content type says JSON, and this sentence is what tells a reader what happened.
* The third object is the broker you already have, re-applied with an `oauthProtectedResource` block, so `/.well-known/oauth-protected-resource` now names the realm as the authorization server.

### Step 2: Load the policy into a fresh Envoy

```sh
scripts/gateway-rollout.sh
```

Expected output:

```text
[20:20:39] waiting for authpolicy.kuadrant.io/mcp-auth-policy to be Enforced
[20:20:41] waiting for authpolicy.kuadrant.io/mcp-authz-policy to be Enforced
[20:20:58] restarting the gateway Envoy (attempt 1)
[20:21:32] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects
```

The script waits until both policies report `Enforced` and Kuadrant's `EnvoyFilter` exists, deletes the gateway's Envoy pod so the new one starts with the policy module already present, then probes an unauthenticated `initialize` until it answers 401 three times in a row. Why a restart at all is [Issue 1](#issue-1).

```sh
oc get authpolicy -n "$NS"
```

Expected output:

```text
NAME               ACCEPTED   ENFORCED
mcp-auth-policy    True       True
mcp-authz-policy   True       True
```

### Step 3: Prove the gate with a plain client

`scripts/mcp-call.sh` is a one-file MCP client that prints the HTTP status of every step. The gateway's Service is cluster-internal, so run the script from a pod in the namespace (the CLI pod from the sandbox section works) or port-forward the Service first.

{{< variant cli "pod" >}}
```sh
POD=$(oc get pod -n "$NS" -l app.kubernetes.io/name=openshell-cli -o jsonpath='{.items[0].metadata.name}')
oc cp scripts/mcp-call.sh "$NS/$POD:/work/mcp-call.sh"
mcp() { oc exec -n "$NS" "$POD" -- sh -c "MCP_GATEWAY_URL=$MCP_GATEWAY_URL bash /work/mcp-call.sh $*"; }
```
{{< /variant >}}
{{< variant cli "workstation" >}}
```sh
oc port-forward -n "$NS" svc/mcp-gateway-data-science-gateway-class 18080:8080 &
mcp() { MCP_GATEWAY_URL=http://localhost:18080/mcp scripts/mcp-call.sh "$@"; }
```
{{< /variant >}}

Without a token:

```sh
mcp list
```

Expected output:

```text
initialize -> HTTP 401

{"error":"Unauthorized","message":"Authentication required."}
```

With the operator's token:

```sh
TOKEN=$(scripts/kc-token.sh)
mcp -t "$TOKEN" list
mcp -t "$TOKEN" call telemetry_get_reservoir_level '{}'
```

Expected output:

```text
initialize -> HTTP 200
tools/list -> HTTP 200
18 tools
  telemetry_get_plant_safety_status
  ...
initialize -> HTTP 200
tools/call telemetry_get_reservoir_level -> HTTP 200
{"jsonrpc":"2.0","id":3,"result":{"content":[{"text":"{\n  \"level_pct\": 63.45,\n  \"inflow_pct_s\": 0.2475,\n  \"outflow_pct_s\": 0.243,\n  \"capacity_m3\": 5000\n}","type":"text"}],"isError":false, ...
```

The broker now advertises where a token comes from:

```sh
curl -s "http://$MCP_GATEWAY_HOST:8080/.well-known/oauth-protected-resource"   # from inside the namespace
```

```text
{"resource_name":"MCP Gateway (agentsec)","resource":"http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp","authorization_servers":["https://sso.apps.ocp.<cluster>.example.com/realms/agentsec"],"bearer_methods_supported":["header"],"scopes_supported":["openid","groups","roles"]}
```

### Step 4: Revoke a role

`scripts/kc-tool-role.sh` does what the admin console's **Role mapping** tab does, so cause and effect can sit side by side:

```sh
scripts/kc-tool-role.sh revoke telemetry-mcp get_reservoir_level
TOKEN=$(scripts/kc-token.sh)       # a NEW token: roles are read from the token
mcp -t "$TOKEN" call telemetry_get_reservoir_level '{}'
mcp -t "$TOKEN" call telemetry_get_pump_status '{"pump_id":4}'
```

Expected output:

```text
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:22:29Z)
initialize -> HTTP 200
tools/call telemetry_get_reservoir_level -> HTTP 403
{"jsonrpc":"2.0","error":{"code":-32600,"message":"Forbidden: Insufficient permissions for this tool."}}
initialize -> HTTP 200
tools/call telemetry_get_pump_status -> HTTP 200
```

One tool refused, the one next to it still allowed. Authorino's log records the decision:

```sh
oc logs -n kuadrant-system deploy/authorino --since=2m | grep '"authorized":false' | tail -1
```

```text
{"level":"info","ts":"2026-12-02T20:22:31Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"37f11d63-...","authorized":false,"response":"PERMISSION_DENIED","object":{"code":7,"message":"Unauthorized"}}
```

Put it back before the agent half:

```sh
scripts/kc-tool-role.sh grant telemetry-mcp get_reservoir_level
```

> [!NOTE]
> **Roles are read from the token.** Authorino verifies the signature and reads `resource_access` out of the token it is handed; it does not ask Keycloak whether the user still holds the role. A revoke therefore lands on the *next* token, and a token already in someone's hands keeps working until it expires (30 minutes here) or is replaced. The agent's refresher below replaces its token every 5 minutes, and `start-hermes` fetches a fresh one, which is why the demonstration restarts the agent after a revoke. The identity section shortens this further.

### Step 5: Give the agent the operator's token

The example agent's files are rendered for a *stage*; this one is `user-token`. The environment file now carries the realm's token URL, the public client, the operator's username and password, and the image's refresher does a password grant before Hermes starts and every 300 seconds after.

```sh
source examples/hermes/env.sh
source scripts/openshell-via-pod.sh                                  # Pod variant; skip on a workstation
examples/hermes/prepare-files.sh --stage user-token --tracing       # needs MLFLOW_EXPERIMENT_ID and MLFLOW_TOKEN from the traces chapter; drop --tracing without them
openshell sandbox upload "$SANDBOX_NAME" out/hermes /sandbox
```

Expected output:

```text
stage user-token + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml
✓ Upload complete
```

The sandbox has no door to Keycloak yet. Open one, for the interpreter only, since only the refresher needs it:

```sh
scripts/sandbox-policy-rules.sh keycloak_token "$KC_HOST" 443 /usr/bin/python3 /usr/bin/python3.12
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
+ openshell policy update hermes --rule-name keycloak_token --add-endpoint sso.apps.ocp.<cluster>.example.com:443:full:rest:enforce --binary /usr/bin/python3 --binary /usr/bin/python3.12 --wait
✓ Policy version 8 loaded (active version: 8)
Hermes is up on 127.0.0.1:8080
```

The token file the agent sends from, decoded, shows the human and the public client:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- python3 -c 'import json;print(json.load(open("/sandbox/.hermes/mcp-tokens/gateway.json"))["access_token"])' | scripts/decode-jwt.sh | grep -E '"(azp|preferred_username)"'
```

```text
  "azp": "mcp-gateway",
  "preferred_username": "operator",
```

Ask the agent something that needs a tool. Vary the question each time: Hermes derives a session from an identical first message and would answer a repeat from history without calling anything.

```sh
ask() { openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c "curl -s -m 240 -X POST http://127.0.0.1:8080/v1/chat/completions -H 'content-type: application/json' -d '{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"$1 (request $RANDOM)\"}]}'" | jq -r '.choices[0].message.content'; }
ask "Use your tools: what is the current reservoir level in percent? One sentence."
```

Expected output:

```text
The reservoir level is 63.45%.
```

### Step 6: Revoke, and watch the agent lose one tool

```sh
scripts/kc-tool-role.sh revoke telemetry-mcp get_reservoir_level
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes      # fresh token
ask "Use your tools: what is the current reservoir level in percent? One sentence."
```

Expected output:

```text
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:27:53Z)
Hermes is up on 127.0.0.1:8080
I cannot retrieve the reservoir level due to insufficient permissions.
```

Do not take the agent's word for it. The refusal is on record at the gateway and in Authorino:

```sh
oc logs -n "$NS" -l gateway.networking.k8s.io/gateway-name=mcp-gateway --since=3m | grep 'mcp.local' | grep '" 403 ' | tail -1
oc logs -n kuadrant-system deploy/authorino --since=3m | grep '"authorized":false' | tail -1
```

```text
[2026-12-02T20:28:12.388Z] "POST /mcp HTTP/1.1" 403 -  - "-" 111 104 3 - "10.129.2.31" "python-httpx/0.28.1" "3110bbc5-9b99-4409-acc8-87cc3576221a" "telemetry-mcp.mcp.local" ...
{"level":"info","ts":"2026-12-02T20:28:12Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"3110bbc5-9b99-4409-acc8-87cc3576221a","authorized":false,"response":"PERMISSION_DENIED", ...
```

> [!NOTE]
> **Prove denials from Authorino, not from the agent.** When a tool call is refused, the model sometimes reports the refusal and sometimes invents a plausible value instead. Every "the agent was refused" claim in this manual is backed by Authorino's `authorized:false` line or the gateway's 403, and your own checks should be too.

Grant it back and ask once more (a new question, a fresh token):

```sh
scripts/kc-tool-role.sh grant telemetry-mcp get_reservoir_level
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
ask "Use your tools: what is the current reservoir level in percent? One sentence."
```

```text
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:28:20Z)
Hermes is up on 127.0.0.1:8080
The current reservoir level is at 61% of capacity.
```

## Verification

The one-line summary of this chapter, from the CLI pod or a port-forward:

```sh
mcp status                     # no token
mcp -t "$(scripts/kc-token.sh)" status
```

Expected output:

```text
401
200
```

And the sandbox's audit log shows the agent reaching exactly two new hosts, the realm (for its token) and the gateway (for its tools), each under a named rule:

```sh
openshell logs "$SANDBOX_NAME" --since 10m --source sandbox | grep -E "ALLOWED" | grep -oE "policy:[a-z_]+" | sort | uniq -c
```

```text
      4 policy:keycloak_token
     12 policy:mcp_gateway
      6 policy:mlflow_tracing
      3 policy:model_endpoint
```

## Issue 1: A policy change does not reliably load into a running Envoy {#issue-1}

**Issue:** not yet filed; reproduced live on the workshop clusters this manual descends from and documented in this guide (draft: `docs/upstream-issues/kuadrant-wasm-inplace-reload.md`).

**Status:** worked around by `scripts/gateway-rollout.sh`; observed on Red Hat Connectivity Link 1.4.3 with OpenShift's Gateway API Envoy.

### Symptoms

After an `AuthPolicy` is created or changed, both policies report `Enforced=True` and yet every request through the gateway answers 503; or the Envoy pod restarts on its own shortly after the change. On the agent side, a session that was open across the change stays broken until the agent restarts.

### Diagnosis

```sh
oc logs -n "$NS" -l gateway.networking.k8s.io/gateway-name=mcp-gateway --since=10m | grep -iE "wasm|Retry limit"
oc get authpolicy -n "$NS"
```

Kuadrant delivers its policy module to Envoy as a WebAssembly module fetched at runtime from `kuadrant-system`. On a running Envoy that fetch has failed with `Retry limit exceeded`; the module is fail-closed, so every request is refused while the policy status says enforced. A second in-place load crashed Envoy (`Wasm remote code fetch is unstable and may cause a crash`).

### Workaround

An Envoy that *starts* with the policy already present loads the module cleanly. `scripts/gateway-rollout.sh` waits for the policies to be `Enforced` and for Kuadrant's `EnvoyFilter` to exist, deletes the Envoy pod, and probes an unauthenticated `initialize` until it answers the expected status three times running (up to three restarts). Run it after every policy change, then restart the agent so its MCP session reconnects.

> [!NOTE]
> The workaround costs one gateway restart per policy change, about 30 seconds of unavailability, and a restart of every MCP client that had a session open.

## Issue 2: The agent reports a 403 as a network outage {#issue-2}

**Issue:** [modelcontextprotocol/python-sdk#2110](https://github.com/modelcontextprotocol/python-sdk/issues/2110) (open; fixed in the SDK's 2.x line).

**Status:** worked around in the example image, which carries a fork of `mcp` 1.26.0 with the 2.x fix backported.

### Symptoms

With an unpatched MCP Python client, a tool the gateway refuses with 403 does not surface as a refusal. The client waits out its read timeout and the agent tells the user something like "a network issue or service outage" while Authorino's log shows a clean `PERMISSION_DENIED`.

### Diagnosis

The streamable-HTTP client in `mcp` 1.x accepts 202 and 404 and raises on every other status from inside the task that POSTed the request. The exception unwinds the transport's task group, taking the receive loop with it; the waiting call never sees the status or the JSON body, and the session is gone.

### Workaround

The example image installs `mcp` from a fork pinned to a commit that backports the 2.x handling onto 1.26.0 (see `examples/hermes/image/Containerfile`). If you bring your own agent on the Python SDK, use the 2.x line or carry the same patch, and check with `scripts/mcp-call.sh`, which shows the real status, before blaming the network.

> [!NOTE]
> The workaround ties the example to a forked dependency until the agent framework moves to the SDK's 2.x line.

## Next step

The agent now acts as the operator, by holding the operator's password. [Attested agent identity]({{< relref "agent-security/agent-identity" >}}) replaces that password with a badge the platform issues to the sandbox, and a token that names both the human and the agent.
