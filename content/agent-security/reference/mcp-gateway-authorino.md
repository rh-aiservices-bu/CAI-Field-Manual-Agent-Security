---
title: "The Gateway's Policy"
description: "How the MCP Gateway enforces identity with Kuadrant and Authorino: two listeners, two hops, the intersection predicate, why one token and not two, and where the intersection really lives."
weight: 86
---

How the MCP Gateway enforces identity with Kuadrant and Authorino: two listeners, two hops, the intersection predicate, why one token and not two, and where the intersection really lives.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The MCP Gateway does not speak SPIFFE, and it does not need to. It is an Envoy gateway with a Kuadrant `AuthPolicy`, and Authorino, the component behind that policy, validates JWTs from an OIDC issuer. So the agent's badge never reaches the gateway. It reaches Keycloak, which mints a token naming both the human and the agent, and the gateway keeps trusting only Keycloak and adds one check: *was this token issued to the attested agent?* This page explains the two hops a tool call makes through the gateway and what each hop checks.

## Version Notes

| Component | Described here |
| --- | --- |
| Red Hat Connectivity Link | 1.4.3 (Kuadrant operator, Authorino 1.4.3, wasm-shim 0.14.x) |
| MCP Gateway operator | 0.7.1 (Tech Preview); broker image `mcp-gateway-rhel9` |
| Gateway API provider | OpenShift's gateway controller (Istio 1.28, Envoy 1.36) |

## Two listeners, two hops

The gateway is one Envoy with two listeners on port 8080, and a tool call crosses it **twice**:

```text
agent --Bearer--> [listener mcp]  --broker--> [listener mcps]  --> MCP server
                  mcp-auth-policy             mcp-authz-policy
                  authN: a JWT from the realm authN: anonymous without x-mcp-toolname,
                                                     the realm's JWT with it
                                              authZ: ('tool:' + toolname) in
                                                     resource_access[servername].roles
                                                     AND azp == the sandbox's SPIFFE ID
```

* **`mcp`** is the public listener, the one the agent dials. Its policy asks only "is this a valid token from my realm?" and answers 401 otherwise.
* **`mcps`** (`*.mcp.local`) is internal. The broker hair-pins each `tools/call` back through it with `x-mcp-servername`, `x-mcp-toolname` and `x-mcp-method` stamped on. The presence of `x-mcp-toolname` is also the switch that turns authentication on for this hop: handshake traffic (`initialize`, `tools/list`, pings) stays anonymous and, in fact, goes straight from the broker to the MCP server's Service without crossing the gateway at all.

Only `tools/call` makes the second crossing. That is why the provenance pipeline filters on `x-mcp-method == tools/call`, and why a session's `initialize` and `notifications/initialized` carry the same tool name as the call that follows.

## The predicates

From `manifests/c3-intersection/mcp-authz-policy.yaml.tmpl`:

```yaml
authorization:
  tool-access-check:
    when:
      - predicate: "request.headers.exists(h, h == 'x-mcp-toolname')"
      - predicate: "request.headers['x-mcp-method'] == 'tools/call'"
    patternMatching:
      patterns:
        - predicate: |
            ('tool:' + request.headers['x-mcp-toolname']) in (has(auth.identity.resource_access) && auth.identity.resource_access.exists(p, p == request.headers['x-mcp-servername']) ? auth.identity.resource_access[request.headers['x-mcp-servername']].roles : [])
        - predicate: "has(auth.identity.azp) && auth.identity.azp == 'spiffe://agentops.lab/ns/<namespace>/sa/<release>-sandbox'"
```

Patterns inside one `patternMatching` block are **AND-ed**. The first asks *may this human do this*: it reads `resource_access` from the token, which Keycloak computed from the operator's roles at mint time. The second asks *is the caller the attested agent*: an exact match on the sandbox's SPIFFE ID, derived from `scripts/env.sh`, with deliberately no fallback to a secret-authenticated client, because a fallback would make a downgrade invisible.

| | operator-only token | exchanged token |
| --- | --- | --- |
| **holds `tool:X`** | 403 (no agent) | **allow** |
| **lacks `tool:X`** | 403 | 403 (the agent alone grants nothing) |

All four cells were driven through the real agent on the test cluster; the captures are in the [intersection chapter]({{< relref "agent-security/agent-identity/enforce-intersection" >}}).

## Why one token, not two

The tempting design is "require the Keycloak token AND a JWT-SVID". **Authorino's `authentication` rules are OR-ed**: any one that succeeds authenticates the request. It cannot express "both must pass" inside one policy. That is the load-bearing reason to bind both facts into a single token through the exchange, and to trust only Keycloak at the gateway.

## Where the intersection really lives

The predicate above does **not** compare the agent's permissions with the operator's. It cannot: the token carries one role list. Keycloak already intersected them at mint time, because the agent client has `fullScopeAllowed: false` and only the `tool-*` default scopes attached to it; a role present in the token means both sides allowed it. A token outside the intersection **cannot be issued at all**, which beats a check that refuses it: if the policy were ever misconfigured, deleted or bypassed on another listener, the mint-time guarantee would still hold.

What the policy must still do is the part Keycloak cannot: confirm the caller is the attested agent (predicate 2), and check the human's permission *at call time* against roles that may have been revoked since the token was minted (predicate 1).

> [!NOTE]
> `resource_access` is read from the token, and OpenShell caches the exchanged token for `cache_ttl_seconds` (300 in this manual's profile). Measured: a role revoked in Keycloak kept working until the cache expired. The role watch in the intersection chapter re-stamps the provider on every role change, which drops the cache, so the next call mints afresh and sees the current roles.

## The fallback that was not needed: Authorino validating the SVID itself

Authorino can treat the SPIRE OIDC Discovery Provider as just another issuer and validate a JWT-SVID read from a custom header on the `mcp` listener, while the `mcps` listener keeps validating the operator's token:

```yaml
authentication:
  spire-svid:
    jwt:
      issuerUrl: https://spire-oidc.<domain>
    credentials:
      customHeader:
        name: x-agent-svid
authorization:
  agent-is-the-sandbox:
    patternMatching:
      patterns:
        - predicate: auth.identity.sub == 'spiffe://agentops.lab/ns/<namespace>/sa/<release>-sandbox'
```

Two independent roots, no Keycloak change at all, and it works with any Keycloak. The cost: the two facts are never bound into one artefact, so a stolen operator token plus any valid SVID would pass. The manual uses the exchange instead, and this route stays here as the documented alternative for a Keycloak that cannot enable the preview features.

## What the policy writes down

On an allowed `tools/call` the policy's success response adds one header to the request forwarded upstream:

```json
x-agent-actor: {"chain":[{"role":"subject","sub":"operator"},
                         {"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],
                "jti":"ntrtte:..."}
```

The actor is created here and nowhere else: this is the one point that has verified both principals. The Kuadrant wasm-shim really does apply Authorino's `response.success.headers` to the upstream request (measured, not inferred). One sharp edge: `response_headers_to_add`, `headers_to_remove` and the query-parameter fields in a success response make the shim **fail the request** ("Unsupported field in OkHttpResponse"); do not add them. [The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) carries this header into the agent's trace.

`jti` identifies the **token**, not the call: with the exchanged token cached, every call in a five-minute window shares one `jti`. The per-call join key is Envoy's `x-request-id`.

## Why a policy change needs a gateway restart

Kuadrant loads its policy module into a *running* Envoy from `kuadrant-system`. On OpenShift Gateway Envoy 1.36 that in-place fetch failed ("Retry limit exceeded"; the module is fail-closed, so every request answered 503 while both policies reported `Enforced=True`), and a second in-place load segfaulted Envoy. An Envoy that *starts* with the policy present loads it cleanly. `scripts/gateway-rollout.sh` therefore waits for the policies to be Enforced, deletes the Envoy pod, and probes an unauthenticated `initialize` until it settles on the expected code three times running.
