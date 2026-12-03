---
title: "Architecture"
description: "One tool call, hop by hop, with what is on the wire at each step; and what runs where after the whole manual is applied."
weight: 87
---

One tool call, hop by hop, with what is on the wire at each step; and what runs where after the whole manual is applied.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A human types *"what is the status of pump 4?"*. Eighteen things happen before the answer comes back. This page is every one of them, with the exact credential on each hop, as measured on the test cluster with everything in this manual applied. Read it to see the whole system at once; read the chapters to build it.

![One tool call, hop by hop](images/tool-call-flow.svg)

## Three questions, three places

| Question | Answered by | Using |
| --- | --- | --- |
| *Which software is asking?* | **SPIRE**, through a socket | what the pod **is**: namespace and ServiceAccount |
| *Did a human authorise this?* | **Keycloak**, through token exchange | a credential the operator authorised, held by the OpenShell gateway |
| *Is this specific call allowed?* | **Authorino**, at the MCP Gateway | the one signed token carrying both of the above |

The design's whole trick is that the third question needs only **one** bearer token, because the first two were already fused into it.

## The eighteen hops

| # | From | To | On the wire | Notes |
| --- | --- | --- | --- | --- |
| 1 | the human's browser | the console (`water-plant-ui`) | `POST /api/chat`, no Authorization | There is no login in the example; the human is a persona. The identity work starts inside the sandbox on purpose |
| 2 | the console | the agent relay, then the OpenShell gateway, then the sandbox | plain HTTP to `agent-relay:8787`; mTLS with the gateway's client certificate from the relay on | The relay holds the certificate so the console does not have to ([Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}})) |
| 3 | the agent | the supervisor (same pod) | `tools/call` to the MCP Gateway URL, whatever the agent puts in `Authorization` | The supervisor's proxy intercepts every outbound connection; the policy's `mcp_gateway` rule lets this one through |
| 4 | the supervisor | SPIRE, via the Workload API socket | `FetchJWTSVID(aud = realm issuer)`, no credential | The kernel identifies the caller; SPIRE issues a 5-minute SVID for the sandbox ServiceAccount |
| 5 | the supervisor | the OpenShell gateway | gRPC `ExchangeProviderSubjectToken` with the sandbox's SVID | "Give me an intermediate token" |
| 6 | the OpenShell gateway | Keycloak | token exchange: `client_assertion` = the **gateway's** SVID, `subject_token` = the stored operator token, `audience` = the sandbox's SPIFFE ID | Two slots, two credentials: which software is asking, and that a human authorised it |
| 7 | Keycloak | the OpenShell gateway | the **intermediate** token: `sub` = operator, `azp` = `delegation-broker`, `aud` = the sandbox's SPIFFE ID | A voucher made out to one bearer; useless to any other sandbox |
| 8 | the OpenShell gateway | the supervisor | the intermediate token only | The stored operator token never leaves the gateway |
| 9 | the supervisor | Keycloak | token exchange: `subject_token` = the intermediate, `client_assertion` = the **sandbox's** SVID | A different signer, hence a second Keycloak client |
| 10 | Keycloak | the supervisor | the **final** token: `sub` = operator, `preferred_username` = operator, `azp` = the sandbox's SPIFFE ID, `aud` = the MCP Gateway URL, `resource_access` = operator's roles ∩ the agent's delegable set | Cached by the supervisor for `cache_ttl_seconds` |
| 11 | the supervisor | the MCP Gateway, listener `mcp` | the same `tools/call`, with `Authorization: Bearer <final token>` placed by the proxy | Only for the host, port and path the profile declares |
| 12 | Envoy (listener `mcp`) | Authorino, then the broker | the token | `mcp-auth-policy`: a valid realm JWT or 401 |
| 13 | the broker | Envoy (listener `mcps`) | the token again, plus `x-mcp-servername`, `x-mcp-toolname`, `x-mcp-method` | The hair-pin; only `tools/call` makes it |
| 14 | Envoy (listener `mcps`) | Authorino | the token and the three headers | `mcp-authz-policy`: `tool:<name>` in `resource_access[<server>]` AND `azp` == the sandbox's SPIFFE ID |
| 15 | Authorino | Envoy | allow, plus `x-agent-actor`; or 403 with a JSON-RPC error body | The actor header is created here and nowhere else |
| 16 | Envoy | the MCP server | the JSON-RPC body plus `x-agent-actor`; the Bearer is **not** forwarded | The server never reads a token: the gate already decided |
| 17 | the MCP server | your API (`plant-api` in the example) | `GET /pumps/4`, no Authorization | Identity stops one hop short of the data; the example's API is unauthenticated |
| 18 | all the way back | the human | the answer, unchecked | Nothing is re-validated on the way back, and the reply carries no identity |

Alongside, not on the request path: the agent's own trace leaves the sandbox through the MLflow relay when the turn ends, and Envoy's hop-14 span, tagged with the actor, reaches the collector and is filed under that trace by the stitcher ([the verified actor]({{< relref "agent-security/provenance/verified-actor" >}})).

## On the wire, step by step {#on-the-wire}

The table above says *what* is on each hop. This is the request itself, captured on the test cluster on 2026-12-03 by minting the tokens by hand and making one real tool call. Hostnames are generalised and the token strings are elided; nothing else is edited.

![One tool call: what the envelope carries at each boundary](images/wire-envelopes.svg)

### 1. The question arrives

The console speaks the OpenAI chat API to the agent relay, which forwards it over mTLS to the exposed sandbox service. No identity is attached: the human is a persona in the example.

```http
POST /v1/chat/completions HTTP/1.1
Host: agent-relay.agentsec-agentops.svc:8787
Content-Type: application/json
X-Hermes-Session-Id: s-18423

{"model":"hermes-agent","messages":[{"role":"user","content":"What is the status of pump 4?"}]}
```

### 2. The agent decides to call a tool

Inside the box the agent writes an ordinary MCP request to the gateway's URL. It attaches no credential: it has none.

```http
POST /mcp HTTP/1.1
Host: mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080
Content-Type: application/json
Accept: application/json, text/event-stream

{"jsonrpc":"2.0","id":3,"method":"tools/call",
 "params":{"name":"telemetry_get_pump_status","arguments":{"pump_id":4}}}
```

**What happens next is invisible to the agent.** The supervisor's proxy holds this connection while it gets a token.

### 3. The supervisor fetches its badge

Not HTTP: a gRPC call on the Workload API socket, which the kernel identifies the caller on. The equivalent by hand is what the SPIRE chapter's test pod runs:

```sh
spire-agent api fetch jwt -audience https://sso.apps.ocp.<cluster>.example.com/realms/agentsec \
  -socketPath /spiffe-workload-api/spire-agent.sock
```

```json
{
  "sub": "spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox",
  "aud": ["https://sso.apps.ocp.<cluster>.example.com/realms/agentsec"],
  "iss": "https://spire-oidc.apps.ocp.<cluster>.example.com",
  "exp": "<iat + 5 minutes>"
}
```

**Transformation:** nothing in, a proof of identity out. The pod sent no secret; SPIRE answered from what the pod *is*.

### 4. Exchange #1, the gateway acting for the human

A plain form POST to the realm's token endpoint. Two credentials in two slots: the gateway's badge says which software is asking, the stored operator token says a human authorised it.

```http
POST /realms/agentsec/protocol/openid-connect/token HTTP/1.1
Host: sso.apps.ocp.<cluster>.example.com
Content-Type: application/x-www-form-urlencoded

grant_type=urn:ietf:params:oauth:grant-type:token-exchange
&client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-spiffe
&client_assertion=<the GATEWAY's JWT-SVID>
&subject_token=<the operator's access token>
&subject_token_type=urn:ietf:params:oauth:token-type:access_token
&audience=spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
```

The reply's `access_token` decodes to:

```json
{
  "sub": "36ab0cac-a4ee-4c8f-ad70-a06f3ff2fa23",
  "azp": "delegation-broker",
  "aud": "spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"
}
```

**Transformation:** a token for *a human* becomes a token for *a human, addressed to one sandbox*.

> [!NOTE]
> There is no `client_id` parameter. With `federated-jwt` Keycloak resolves the client from the assertion's `sub`; sending `client_id=delegation-broker` fails with `client_id parameter does not match sub claim`.

### 5. Exchange #2, the sandbox completing it

The same endpoint, with the **sandbox's** badge as the assertion and the intermediate token as the subject. No `audience` this time: the agent client's own mapper sets it.

```http
grant_type=urn:ietf:params:oauth:grant-type:token-exchange
&client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-spiffe
&client_assertion=<the SANDBOX's JWT-SVID>
&subject_token=<the intermediate token>
&subject_token_type=urn:ietf:params:oauth:token-type:access_token
```

The full response, as returned:

```json
{
  "access_token": "<jwt>",
  "expires_in": 1799,
  "refresh_expires_in": 0,
  "token_type": "Bearer",
  "not-before-policy": 0,
  "session_state": "3b0053c6-f4a0-70c3-b40f-2b81a4a5db6b",
  "scope": "roles groups tool-get_pump_status tool-stop_pump tool-emergency_shutdown ...",
  "issued_token_type": "urn:ietf:params:oauth:token-type:access_token"
}
```

**Transformation:** the signer changes, so the token's `azp` changes with it. That `access_token` now carries `sub` = the operator and `azp` = the sandbox's SPIFFE ID; it is taken apart claim by claim in [JWT-SVID anatomy]({{< relref "agent-security/reference/jwt-svid-anatomy#three-tokens" >}}). Note `expires_in: 1799`, while the supervisor caches it for only 300 seconds.

### 6. The call leaves the box

The proxy releases the request from step 2, with one header added:

```http
POST /mcp HTTP/1.1
Host: mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080
Authorization: Bearer <the final token>
Content-Type: application/json

{"jsonrpc":"2.0","id":3,"method":"tools/call",
 "params":{"name":"telemetry_get_pump_status","arguments":{"pump_id":4}}}
```

That Bearer is the token exchange #2 returned. Decoded, it is the one thing the gateway will decide on, so it is worth seeing in full:

```json
{"alg": "RS256", "typ": "JWT", "kid": "zdepE1GI97ESgFMXeDSYECXvYcv8ArILX7Y01cMf4k4"}
{
  "iss": "https://sso.apps.ocp.<cluster>.example.com/realms/agentsec",
  "sub": "36ab0cac-a4ee-4c8f-ad70-a06f3ff2fa23",
  "preferred_username": "operator",
  "azp": "spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox",
  "aud": "http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp",
  "iat": "1796292014 (2026-12-03T10:00:14Z)",
  "exp": "1796293813 (2026-12-03T10:30:13Z)",
  "jti": "ntrtte:e8a2fc4a-2106-0c8a-80c9-3ab0f4d40297",
  "typ": "Bearer",
  "sid": "95f5a6ec-4345-c0aa-99da-69caf27b8dc9",
  "groups": ["operators"],
  "resource_access": {
    "agentsec-agentops/telemetry-mcp": {
      "roles": ["tool:get_all_pump_status", "tool:get_plant_safety_status", "tool:get_reservoir_level",
                "tool:get_valve_positions", "tool:get_water_quality", "tool:get_pump_status"]
    },
    "agentsec-agentops/maintenance-mcp": {
      "roles": ["tool:get_maintenance_record", "tool:list_work_orders", "tool:create_work_order",
                "tool:search_maintenance_history", "tool:update_work_order"]
    },
    "agentsec-agentops/control-mcp": {
      "roles": ["tool:dump_plant_configuration", "tool:open_valve", "tool:start_pump",
                "tool:emergency_shutdown", "tool:set_pump_speed", "tool:close_valve", "tool:stop_pump"]
    }
  },
  "scope": "tool-get_maintenance_record roles tool-create_work_order tool-search_maintenance_history tool-dump_plant_configuration tool-start_pump tool-update_work_order tool-get_all_pump_status groups tool-get_valve_positions tool-close_valve tool-open_valve tool-get_reservoir_level tool-emergency_shutdown tool-set_pump_speed tool-get_pump_status tool-stop_pump tool-get_plant_safety_status tool-get_water_quality tool-list_work_orders"
}
```

Four claims carry the whole design, and two of them are what the gateway tests two steps later:

| Claim | Value here | Why it matters |
| --- | --- | --- |
| `sub` + `preferred_username` | the operator's uuid, `operator` | **the human.** Put there by the subject token of exchange #1 and a mapper on the agent client |
| `azp` | the sandbox's SPIFFE ID | **the agent.** It is this value because the client that signed exchange #2 *is* the sandbox, and its Keycloak client id is its SPIFFE ID |
| `resource_access` | 18 `tool:*` roles across the three servers | **the permissions.** Keycloak intersected the operator's roles with the agent's `tool-*` scopes; neither side alone could widen it |
| `aud` | the MCP Gateway's `/mcp` URL | **where it may be spent.** Authorino rejects a token minted for anything else |

`scope` is the agent's delegable set, one `tool-<name>` per tool. It does nothing at request time; it is what *produced* `resource_access`. Claim by claim, including the ones not shown here, is in [JWT-SVID anatomy]({{< relref "agent-security/reference/jwt-svid-anatomy#three-tokens" >}}).

**Transformation:** `+ Authorization`, and only on requests to the host, port and path the provider profile names. Anything else leaving the box gets nothing. Note what the agent itself still holds: nothing. It never saw this token, and the header was added after its process handed the request to the proxy.

### 7. Through the gateway, twice

The request passes the gateway twice, because the first pass cannot see which tool is being called. The tool name is inside the JSON body, as `telemetry_get_pump_status`, and the gateway reads headers, not bodies.

**First pass.** The gateway checks the token is a valid one from the realm, and nothing else. A request without one is refused with 401 here.

In:

```http
POST /mcp
Host: mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080
Authorization: Bearer <the final token>

{"jsonrpc":"2.0","id":3,"method":"tools/call",
 "params":{"name":"telemetry_get_pump_status","arguments":{"pump_id":4}}}
```

Out: the same request, handed to the gateway's broker.

**The broker** splits the federated name into the server (`telemetry-mcp`) and the tool (`get_pump_status`), and sends the call back into the gateway addressed to that server, with those two facts now in headers.

**Second pass.** The gateway can now ask the real question: does this human hold `tool:get_pump_status` on this server, and is the caller the attested agent? Both come from the token: `resource_access` and `azp`. A request that fails either is refused with 403 here.

In:

```http
POST /mcp
Host: telemetry-mcp.mcp.local
Authorization: Bearer <the final token>
x-mcp-servername: agentsec-agentops/telemetry-mcp
x-mcp-toolname: get_pump_status
x-mcp-method: tools/call

<the same body>
```

Out, on allow: the same request with the verified actor attached, and the Authorization header dropped.

```http
POST /mcp
Host: telemetry-mcp.mcp.local
x-agent-actor: {"chain":[{"role":"subject","sub":"operator"},
                         {"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],
                "jti":"ntrtte:4c35e250-e463-9f9a-8d63-d257d12a0942"}

<the same body>
```

The gateway writes one log line per pass. This is the second, where the decision was made:

```text
AGENT-ACTOR ts=2026-12-03T12:00:54.623Z reqid=24c25af2-63f0-9471-a791-675ed12780b8
  authority=telemetry-mcp.mcp.local path=/mcp tool=get_pump_status
  server=agentsec-agentops/telemetry-mcp mcpmethod=tools/call
  actor={"chain":[{"role":"subject","sub":"operator"},
                  {"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],
         "jti":"ntrtte:4c35e250-e463-9f9a-8d63-d257d12a0942"} status=200 dur=58
```

**Transformation:** the broker adds `x-mcp-servername`, `x-mcp-toolname` and `x-mcp-method`; the authorization check then adds `x-agent-actor` and removes `Authorization`. The actor is written here and nowhere else; everything downstream copies it.

Two things in that capture that are easy to misread:

* One tool call produces three log lines: `initialize`, `notifications/initialized` and `tools/call`. The broker opens a new MCP session with the server for the call, and stamps the same tool name on all three. Only the `tools/call` line is an invocation, which is what the provenance pipeline filters on.
* All three share one `jti`. The token was minted once and cached, so `jti` identifies the credential, not the call. To follow a single call across logs and traces, use `reqid`.

### 8. What the tool server and your API see

The MCP server's own log, and then the example's API:

```text
telemetry-mcp   INFO: 10.131.0.112:53876 - "POST /mcp HTTP/1.1" 200 OK
plant-api       INFO: 10.128.2.26:45370 - "GET /pumps/4 HTTP/1.1" 200 OK
```

**Transformation:** `- Authorization`. The tool server is handed the body and the actor header, no token: the decision was already made. Its own call to the plant API carries nothing at all.

### 9. The answer comes back

```json
{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"{\n  \"id\": 4,\n  \"model\": \"KSB Etanorm 150-400\",\n  \"running\": true,\n  \"speed_pct\": 100.0,\n  \"bearing_temp_c\": 64.7,\n  \"vibration_mm_s\": 6.62\n}"}],"isError":false,
 "structuredContent":{"id":4,"running":true,"speed_pct":100.0,"bearing_temp_c":64.7,"vibration_mm_s":6.62}}}
```

**Transformation:** none. Nothing is re-checked on the way back, and the reply carries no identity. What makes the call auditable is the record written at step 7, not anything in this body.

## The three transformations

1. **Nothing becomes a human.** Hops 1 to 3 carry no identity. The operator becomes a real subject only at hop 10, and only because the OpenShell gateway held a credential the human authorised.
2. **A secret becomes an attested workload.** Hops 4 to 9 replace "knows a string" with "is this pod", twice, with two different SVIDs, which is why there are two Keycloak clients.
3. **Eighteen permissions become the intersection.** Hop 10 intersects the human's roles with what the agent may be delegated. Hops 12 to 15 only check what is already there.

## What runs where

After every chapter, tenant `agentsec`:

| Component | Namespace | Kind | Created by |
| --- | --- | --- | --- |
| Agent Sandbox, RHOAI, RHCL and MCP Gateway operators | `agent-sandbox-system`, `redhat-ods-operator`, `kuadrant-system` | Subscriptions | [Operators]({{< relref "agent-security/sandbox/operators" >}}) |
| DataScienceCluster, Kuadrant, MLflow, the AdminNetworkPolicy | cluster-scoped; MLflow runs in `redhat-ods-applications` | CRs | [Platform]({{< relref "agent-security/sandbox/platform" >}}) |
| OpenShell gateway (`agentsec-openshell-0`), its Secrets, the CLI pod | `agentsec-agentops` | StatefulSet, Deployment | [The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) |
| the sandbox (`default--hermes`) | `agentsec-agentops` | Sandbox CR, pod | [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) |
| the example's plant API and three MCP servers; the Gateway (`mcp-gateway`), its Envoy, the broker, routes and registrations | `agentsec-agentops` | Deployments, MCPServer, Gateway, MCPGatewayExtension, HTTPRoute, MCPServerRegistration | [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) |
| `mlflow-relay`, ServiceAccount `agent-tracing` | `agentsec-agentops` | Deployment, Service, Role | [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) |
| `agent-relay`, the example console | `agentsec-agentops` | Deployments, Route | [Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}}) |
| Keycloak, PostgreSQL | `keycloak` | Keycloak CR, Deployment | [Keycloak]({{< relref "agent-security/user-permissions/keycloak" >}}) |
| realm `agentsec` | `keycloak` (the import), the realm itself in Keycloak | KeycloakRealmImport | [The realm]({{< relref "agent-security/user-permissions/realm" >}}) |
| `mcp-auth-policy`, `mcp-authz-policy` | `agentsec-agentops` | AuthPolicy | [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) |
| SPIRE server, agents, CSI driver, OIDC provider | `zero-trust-workload-identity-manager` | the five `cluster` CRs | [SPIRE]({{< relref "agent-security/agent-identity/spire" >}}) |
| the realm's `spiffe` identity provider, `delegation-broker`, the agent client; provider `mcp`; `operator-token-restamp` | the realm; the OpenShell gateway; `agentsec-agentops` | REST objects, provider, Deployment | [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) |
| `role-watch` | `agentsec-agentops` | Deployment | [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) |
| `mcp-provenance-collector` (collector plus stitcher), the EnvoyFilter | `agentsec-agentops` | Deployment, EnvoyFilter | [The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) |

## What is not on this path

* The MCP servers and the example's API were deliberately left untouched: the identity story must not require patching every tool server, most of which you may not own. Everything happens at the gateway and in telemetry.
* The console passes no human identity to the agent. Making it do so (a real login) would be a different project, and would not by itself make the agent's actions attributable.
