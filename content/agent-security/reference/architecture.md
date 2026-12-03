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
