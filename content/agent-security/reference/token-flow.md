---
title: "The Token Flow"
description: "How a sandbox gets an SVID and trades it: OpenShell's dynamic token grants, the two-stage exchange through the OpenShell gateway, and why the agent never holds the result."
weight: 83
---

How a sandbox gets an SVID and trades it: OpenShell's dynamic token grants, the two-stage exchange through the OpenShell gateway, and why the agent never holds the result.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The [sandbox section]({{< relref "agent-security/sandbox" >}}) already shows the core trick with the model key: the agent is handed an opaque placeholder and the supervisor swaps in the real key on the way out. **Dynamic token grants** use the same trick, but the real token is no longer a stored secret. The supervisor *mints it on demand* from the sandbox's SPIFFE identity, and because a badge alone names no human, it first asks the OpenShell gateway to turn the operator's stored authorisation into something addressed to this one sandbox. Two exchanges, two badges, one token that names both.

![The two-stage exchange](images/token-exchange.svg)

## Version Notes

| Component | Described here |
| --- | --- |
| OpenShell | 0.0.116 (gateway, supervisor and CLI). `token_exchange` grants exist since 0.0.113 (PR #1970) |
| SPIRE Broker API (shared supervisors) | merged upstream after 0.1.9, unreleased and **not used** here |
| Keycloak | RHBK 26.4.18 with `spiffe` and `client-auth-federated` enabled |

## The cast

| Who | Where | Has a SPIFFE identity? | Role |
| --- | --- | --- | --- |
| **Agent** | inside the sandbox | no, and does not need one | Sends plain HTTP to the MCP Gateway. Holds nothing |
| **Supervisor** and its egress proxy | the sandbox pod, outside the agent's reach | **yes**, from the Workload API socket | Matches traffic to a provider endpoint, fetches or caches the token, places `Authorization: Bearer` |
| **OpenShell gateway** | its own StatefulSet | **yes**, its own SVID | Stores the operator's token (never handed to the sandbox) and performs the intermediate exchange |
| **SPIRE Agent** | each node | - | Attests the supervisor and the gateway, hands out SVIDs |
| **Keycloak** | the realm's token endpoint | - | Accepts a JWT-SVID as client authentication, issues access tokens (RFC 8693 exchange) |
| **MCP Gateway** | the tenant namespace | - | Verifies the Keycloak token and decides per tool ([the gateway's policy]({{< relref "agent-security/reference/mcp-gateway-authorino" >}})) |

## Step one: how the sandbox gets its SVID

The Kubernetes driver mounts the SPIRE agent's socket into each sandbox pod when the chart value `server.providerTokenGrants.spiffe.enabled` is true (`manifests/c2-identity/values-openshell-spiffe.yaml`). The gateway's own pod mounts it too. The supervisor calls `FetchJWTSVID(audience=<realm issuer>)`; the SPIRE agent attests the pod and returns a JWT-SVID whose `sub` is the sandbox ServiceAccount's SPIFFE ID.

> [!NOTE]
> OpenShell also has a *shared-supervisor* mode where the gateway asks SPIRE's experimental Broker API for a sandbox's SVID on its behalf (`[openshell.gateway.spiffe_broker]`). It is unreleased as of 0.1.9, unverified against ZTWIM, and this manual's supervisors are dedicated, so it is not used. [Newer OpenShell]({{< relref "agent-security/openshell-newer" >}}) tracks it.

## Step two: how the SVID becomes a Keycloak token

The provider profile describes it per credential. This is `profiles/mcp-token-exchange-profile.yaml.tmpl`, abridged:

```yaml
credentials:
  - name: operator_token            # broker-only: the gateway holds it, the sandbox never sees it
    required: true
  - name: gateway_token
    auth_style: bearer
    header_name: authorization
    env_vars: [MCP_GATEWAY_TOKEN]
    token_grant:
      grant_type: token_exchange
      token_endpoint: https://<keycloak>/realms/<realm>/protocol/openid-connect/token
      jwt_svid_audience: https://<keycloak>/realms/<realm>
      client_assertion_type: urn:ietf:params:oauth:client-assertion-type:jwt-spiffe
      subject_token:
        source: provider_credential
        credential: operator_token
      cache_ttl_seconds: 300
endpoints:
  - host: <the MCP Gateway's Service>
    port: 8080
    path: /mcp
    protocol: rest
    access: full
```

### `client_credentials`: "I am this workload"

The default grant type, not used here, but the simpler half of the picture:

```text
supervisor --FetchJWTSVID(aud=realm)--> SPIRE agent
supervisor --POST token_endpoint  grant_type=client_credentials
             client_assertion_type=...:jwt-spiffe  client_assertion=<JWT-SVID>--> Keycloak
Keycloak   --verifies the SVID with SPIRE's JWKS, maps sub to a client--> access token
supervisor --places the Bearer on matching requests--> MCP Gateway
```

The token names *the workload only*. That is fine for machine-to-machine traffic, but it loses "on behalf of which user".

### `token_exchange`: "this workload, acting for this user"

```text
0. The operator's token is stored on the GATEWAY as the provider's operator_token
   (scripts/seed-mcp-provider.sh). It never enters the sandbox.

1. The agent sends HTTP to the MCP Gateway endpoint. The supervisor's proxy intercepts it.
2. The supervisor fetches its own JWT-SVID and asks the OpenShell GATEWAY for an intermediate token.
3. The gateway verifies the supervisor's SVID (issuer, audience, signature, trust domain), checks the
   provider is attached to THIS sandbox, fetches its OWN SVID, and calls Keycloak:
     grant_type=urn:ietf:params:oauth:grant-type:token-exchange
     subject_token=<operator_token>
     audience=<the sandbox's SPIFFE ID>        <- the intermediate token is bound to this sandbox
     client_assertion=<the GATEWAY's JWT-SVID>  <- signed by the delegation-broker client
4. Keycloak returns the INTERMEDIATE token (sub = operator, azp = delegation-broker, aud = the sandbox's SPIFFE ID).
5. The supervisor exchanges again at Keycloak:
     subject_token=<intermediate>
     client_assertion=<the SANDBOX's JWT-SVID>   <- signed by the agent client, whose id IS that SPIFFE ID
6. Keycloak returns the FINAL token: sub = operator, azp = the sandbox's SPIFFE ID, aud = the MCP Gateway,
   resource_access = the operator's roles ∩ the agent's delegable scopes. The supervisor caches it
   (cache_ttl_seconds) and places Authorization: Bearer <final> on the request.
7. The MCP Gateway verifies the realm token and checks the tool role and azp.
```

What each party proves:

* **The operator**: that a human authorised this, through the stored token.
* **The gateway**: that it is the real OpenShell gateway (its SVID), so only it can turn a user token into an intermediate.
* **The sandbox**: that it is the sandbox the intermediate was minted for (the audience is its SPIFFE ID, and it signs with its own SVID).
* **The agent**: nothing. It cannot steal any of it.

## Why `azp` is a SPIFFE ID and not a friendly name

`azp` names the Keycloak client that signed the *last* exchange, and that client's id must appear in the intermediate token's audience, which OpenShell fixes to the supervisor's SVID subject. So the agent client has to be *named* by that SPIFFE ID, and the [intersection predicate]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) is an exact match on `spiffe://agentops.lab/ns/<namespace>/sa/<release>-sandbox`, derived from `scripts/env.sh` rather than typed. This is forced by the design, not chosen.

## What the proxy actually does with the header

For a dynamic grant the supervisor's proxy **places** the `Authorization` header on requests to the profile's endpoint, whatever the agent sent. Measured on the test cluster: a request with no header and a request with the literal `Bearer ${MCP_GATEWAY_TOKEN}` both arrived at the gateway carrying the real token. `MCP_GATEWAY_TOKEN` is never in the sandbox's environment. The example's token file holds a dummy marker only so the agent's MCP client is content; it is belt-and-braces, not load-bearing.

## Two things the manual does differently from the upstream sketch

* **Step 0 is not `--from-oidc-token`.** The manual's OpenShell gateway is registered with mTLS, not OIDC, so the operator's token is stored with `openshell provider create --credential operator_token=<token>` and renewed by the re-stamp Deployment (`manifests/c2-identity/operator-token-restamp.yaml.tmpl`), because a broker-only credential cannot refresh itself and the realm's `accessTokenLifespan` is 1800 seconds.
* **The re-stamp is also the revocation lever.** `openshell provider update` bumps the provider revision in the supervisor's cache key, which drops every cached exchanged token. Without it, a role revoked in Keycloak keeps working for up to `cache_ttl_seconds`. The role watch in [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) re-stamps on every change.

## What Keycloak needs for this to work

1. A way to accept a JWT-SVID as client authentication with `client_assertion_type=...:jwt-spiffe`: the `spiffe` identity provider plus the `federated-jwt` client authenticator, preview since 26.4. [Keycloak's trust]({{< relref "agent-security/reference/keycloak-trust" >}}) has the details.
2. One client per SPIFFE identity: `delegation-broker` for the gateway, the agent client for the sandbox.
3. Standard Token Exchange enabled on both clients (`standard.token.exchange.enabled`), and the audience rule satisfied: the requesting client must be the subject token's `azp` or appear in its `aud`, which is what the audience mappers in `scripts/apply-realm-identity.sh` are for.

## Still open

**Per-tool tokens.** `token_grant` takes one fixed `scopes` list per profile and its `audience_overrides` select on host, port and path only, while every MCP tool call goes to the same `/mcp` path with the tool named in the JSON-RPC body. So the minted token carries the agent's whole delegable set ∩ the operator's roles, not the single tool in flight. A patch to OpenShell adding `mcp_method` and `mcp_name` selectors is built and half verified; see [Experimental: per-tool token minting]({{< relref "agent-security/experimental/per-tool-tokens" >}}).
