---
title: "Identifiers"
description: "Every name in this manual that is an identity rather than a label, and the other places each one must match exactly."
weight: 89
---

Every name in this manual that is an identity rather than a label, and the other places each one must match exactly.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Several of the names in this manual are not cosmetic. A SPIFFE ID is also a Keycloak client id and a value in a CEL predicate; an MCP server's registration name is also a Keycloak client id and the home of its roles. Change one without the others and nothing says why calls fail. Every one of them is derived in `scripts/env.sh` from the tenant word and the cluster domain, which is the whole reason that file exists. This page lists them.

## Derived from the tenant word

With `TENANT=agentsec` (the default):

| Variable | Value | It is | Must match |
| --- | --- | --- | --- |
| `TENANT` | `agentsec` | the one word you choose | nothing else; everything below derives from it |
| `NS` | `agentsec-agentops` | the tenant namespace | the namespace label `agent-security/tenant: "true"` (the AdminNetworkPolicy's selector); the first half of every per-server Keycloak client id |
| `OPENSHELL_RELEASE` | `agentsec-openshell` | the Helm release; **must contain `openshell`** | the gateway's ServiceAccount (`<release>`), the sandbox ServiceAccount (`<release>-sandbox`), the gateway Service and pod (`<release>-0`), the SCC RoleBinding's subject, the NetworkPolicies' `app.kubernetes.io/instance` |
| `BROKER_SPIFFE_ID` | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell` | the OpenShell gateway's identity | `jwt.credential.sub` on the `delegation-broker` client |
| `AGENT_SPIFFE_ID` | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox` | the sandbox's identity | the agent client's **id** in the realm, its `jwt.credential.sub`, the `azp` predicate in `mcp-authz-policy`, and the `azp` the actor header reports |
| `REALM` | `agentsec` | the Keycloak realm | `REALM_ISSUER` and `TOKEN_ENDPOINT` below; the realm name in every AuthPolicy's `issuerUrl` |
| `MLFLOW_EXPERIMENT` | `agentsec` | the experiment the agent's and the gateway's spans land in | the exporter config in the sandbox and the collector's init container |
| `MCP_PROVIDER`, `MODEL_PROVIDER` | `mcp`, `model` | the OpenShell providers | the `--provider` flags on `sandbox create`; the re-stamp and role-watch Deployments' `MCP_PROVIDER` |

## Derived from the cluster

| Variable | Value | Must match |
| --- | --- | --- |
| `DOMAIN` | `oc get ingresses.config/cluster -o jsonpath='{.spec.domain}'` | nothing directly; the two hosts below derive from it |
| `KC_HOST` | `sso.<domain>` | the Keycloak CR's `hostname`, its Route, and `REALM_ISSUER = https://<KC_HOST>/realms/<REALM>`, which is the `issuerUrl` in every AuthPolicy, the `jwt_svid_audience` in the token-exchange profile, and the `aud` of every JWT-SVID Keycloak sees |
| `SPIRE_OIDC_HOST` | `spire-oidc.<domain>` | `SpireServer.jwtIssuer`, `SpireOIDCDiscoveryProvider.jwtIssuer`, the operator-managed Route, the `iss` of every JWT-SVID, and the `bundleEndpoint` (`https://<host>/keys`) of the realm's `spiffe` identity provider. Kept short because the Route host must be a 63-character DNS label |
| `MCP_GATEWAY_HOST` | `mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local` | the Service OpenShift's gateway controller creates for the Gateway (`<gateway>-<class>`): the broker's `publicHost` and `privateHost`, the host the sandbox's `mcp_gateway` rule opens, the profile endpoint the exchanged token is placed on, and the `aud` the agent client's mapper puts in that token (`MCP_GATEWAY_URL`) |

## Fixed on purpose

| Name | Value | Why fixed |
| --- | --- | --- |
| `TRUST_DOMAIN` | `agentops.lab` | part of every SPIFFE ID, so part of every Keycloak client id and predicate above. Deriving it from the cluster domain would invalidate all of them on a rebuild |
| `GATEWAY_NAME`, `GATEWAY_CLASS` | `mcp-gateway`, `data-science-gateway-class` | the AdminNetworkPolicy selects Envoy pods by the gateway name; the class is RHOAI's |
| `PUBLIC_CLIENT_ID` | `mcp-gateway` | the Keycloak client humans get tokens from; the `azp` of a password-grant token |
| `BROKER_CLIENT_ID` | `delegation-broker` | the Keycloak client the OpenShell gateway authenticates as; the `azp` of the intermediate token |
| the `spiffe` identity provider alias | `spiffe` | `jwt.credential.issuer` on both federated clients |
| the client authentication flow | `clients-federated` | the realm's `clientAuthenticationFlow` after `scripts/apply-realm-identity.sh` |

## Per MCP server

For each server named in the example's `tools.tsv` (for example `telemetry-mcp`):

| Name | Value | It is | Must match |
| --- | --- | --- | --- |
| the `MCPServer` and its Service | `telemetry-mcp` | the server | the HTTPRoute's `backendRefs`, and the hostname `telemetry-mcp.mcp.local` on the `mcps` listener |
| the `MCPServerRegistration` | `telemetry-mcp` | how the broker knows the server | `x-mcp-servername` = `<namespace>/<registration>` = `agentsec-agentops/telemetry-mcp`, which is the Keycloak **client id** that holds the server's `tool:*` roles, and the key the policy looks up in `resource_access` |
| the registration's `prefix` | `telemetry_` | how tools are named on the federated list | the tool names the agent sees (`telemetry_get_pump_status`); the span names `hermes_otel` writes (`tool.mcp_gateway_telemetry_get_pump_status`), which the stitcher matches by suffix |
| the roles | `tool:get_pump_status`, ... | one permission per tool, **without** the prefix | `x-mcp-toolname` (the broker strips the prefix), the `tool-<name>` client scopes on the agent client, and the `('tool:' + toolname)` predicate |

## Headers and keys on the wire

| Name | Set by | Read by |
| --- | --- | --- |
| `x-mcp-servername`, `x-mcp-toolname`, `x-mcp-method` | the broker's ext_proc, on the `mcps` hop | the AuthPolicy predicates, the access log, the span tags |
| `x-agent-actor` | Authorino, on allow | the MCP server (if it cares), the access log, the span tag `provenance.actor` |
| `x-request-id` | Envoy, per request | the access log; the per-call join key |
| `jti` | Keycloak, per token | the actor header; identifies the token, not the call |
| `X-MLflow-Workspace`, `x-mlflow-experiment-id` | the agent's exporter and the collector | MLflow: which namespace to authorise against and which experiment to file under |

## The two renames in this manual

Readers coming from the workshop this manual was extracted from will find three names changed, all generic now: the actor header is `x-agent-actor` (was `x-waterplant-actor`), the span tags are `provenance.*` (were `waterplant.*`), and the access-log prefix is `AGENT-ACTOR`. The provider profiles are `model-endpoint` and `mcp-token-exchange`.
