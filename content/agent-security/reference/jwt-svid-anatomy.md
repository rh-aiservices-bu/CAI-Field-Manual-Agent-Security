---
title: "JWT-SVID Anatomy"
description: "The three tokens on the path, claim by claim: what each one proves, who issues it, who reads it, and which claim the gateway's policy actually tests."
weight: 84
---

The three tokens on the path, claim by claim: what each one proves, who issues it, who reads it, and which claim the gateway's policy actually tests.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Three tokens cross the wire between the sandbox and a tool call, and all three are JWTs, which makes them easy to confuse. They are not interchangeable: each proves one thing, to one audience, and is then thrown away. This page opens all three and says, claim by claim, who writes it and who reads it.

The short version: a **badge** proves *which software this is*; a **ticket** proves *what it may do and for whom*; and the badge exists only to get the ticket.

![Anatomy of a JWT-SVID](images/jwt-svid-card.svg)

## The three tokens at a glance {#three-tokens}

| | 1. JWT-SVID | 2. Intermediate token | 3. Access token |
| --- | --- | --- | --- |
| **Nickname** | the badge | the addressed ticket | the ticket |
| **Issued by** | SPIRE | Keycloak | Keycloak |
| **Held by** | the supervisor, and the OpenShell gateway | the OpenShell gateway, for a moment | the supervisor, cached 300 s |
| **Shown to** | Keycloak only | Keycloak only (exchange #2) | the MCP Gateway |
| **Proves** | which workload this is | that the gateway may act for this user, towards one sandbox | that this agent may call this tool for this human |
| **Identity inside** | `sub` = a SPIFFE ID | `sub` = the human, `aud` = the sandbox | `sub` = the human, `azp` = the agent |
| **Lifetime** | 5 minutes | seconds; consumed at once | 30 minutes, cached 300 s |
| **If stolen** | useless outside its audience, dead in 5 minutes | useless without the sandbox's badge | works until it expires: this is the one worth protecting |

The agent's own process holds none of them. The supervisor fetches the badge, performs both exchanges, and writes the access token onto the request as it leaves the box ([the token flow]({{< relref "agent-security/reference/token-flow" >}})).

## Version Notes

| Component | Described here |
| --- | --- |
| SPIRE (via ZTWIM) | 1.1.3, `defaultJWTValidity: 5m0s` |
| Red Hat build of Keycloak | 26.4.18, `accessTokenLifespan: 1800`, RFC 8693 standard token exchange |
| OpenShell | 0.0.116, `jwt_svid_audience`, `cache_ttl_seconds: 300` |
| Validation status | every token below was fetched or minted on the test cluster (ttb76), 2026-12-02 and 2026-12-03 |

## Token 1: the JWT-SVID, the badge

A JWT-SVID is an ordinary JWT signed by the SPIRE Server in which **`sub` is the SPIFFE ID** of the workload. It says which software this is and nothing else: no roles, no username, no permissions.

### A real one, decoded

Fetched by the test pod in the [SPIRE chapter]({{< relref "agent-security/agent-identity/spire" >}}) and printed with `scripts/decode-jwt.sh`:

```json
{"alg": "RS256", "kid": "NQu5anYhpnO766Wyaur4dsa5ZftFVCsm", "typ": "JWT"}
{
  "aud": ["agent-security-test"],
  "exp": "1796243831 (2026-12-02T20:37:11Z)",
  "iat": "1796243531 (2026-12-02T20:32:11Z)",
  "iss": "https://spire-oidc.apps.ocp.<cluster>.example.com",
  "sub": "spiffe://agentops.lab/ns/agentsec-agentops/sa/default"
}
```

Five minutes between `iat` and `exp`. The audience is whatever the caller asked for; the subject is whatever SPIRE decided the caller *is*. This one belongs to the test pod, which ran as the namespace's `default` ServiceAccount, hence `sa/default`.

### Claim by claim

| Claim | Required | What it means | Who sets it | Who reads it here |
| --- | --- | --- | --- | --- |
| `sub` | **yes** | The SPIFFE ID: the only identity in the token | SPIRE, from the matched registration entry. The workload cannot choose it | Keycloak, to find the client whose `jwt.credential.sub` matches |
| `aud` | **yes** | Who may accept this token. A verifier **must** reject one that does not name it | The workload, in `FetchJWTSVID(audience=...)`. OpenShell fixes it to the realm issuer (`jwt_svid_audience`) | Keycloak, to refuse a badge minted for something else |
| `exp` | **yes** | Expiry; five minutes here | SPIRE (`SpireServer.defaultJWTValidity`) | Keycloak |
| `iat` | optional | Issued at | SPIRE | - |
| `iss` | optional in the spec | The issuer URL, so an OIDC verifier can find the keys | SPIRE (`SpireServer.jwtIssuer`) | Keycloak, to fetch the JWKS it trusts |
| `kid` (header) | **yes** | Which public key in the JWKS signed this | SPIRE | Keycloak |
| extra claims | no | SPIRE can add custom claims with a CredentialComposer plugin | SPIRE configuration | not used here |

**What is deliberately not in it:** no roles, no scopes, no username, no `azp`, no `jti`. A badge says *which workload*, never *what it may do* or *for whom*. Permissions come from the relying party: Keycloak roles here, Authorino rules at the gateway.

### How a verifier checks one

1. Read `kid` from the header.
2. Fetch the JWKS: from the trust bundle, or over OIDC, where `iss` plus `/.well-known/openid-configuration` gives `jwks_uri`, served by `spire-spiffe-oidc-discovery-provider`. On the test cluster that JWKS held three keys.
3. Verify the signature with the key whose `kid` matches.
4. `exp` is in the future, allowing small clock skew.
5. `aud` contains *my* identifier. This is the critical one: it stops a badge minted for Keycloak being replayed anywhere else.
6. `sub` is a SPIFFE ID I trust: an exact match, or a prefix such as `spiffe://<td>/ns/agentsec-agentops/`.

### The agent's own badge

The sandbox gets the same kind of token, with the difference that is the whole point of the identity section: its `sub` is the agent's SPIFFE ID.

```text
spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
         |             |                    |
         trust domain  namespace            ServiceAccount the sandbox pod runs as
```

The ServiceAccount is `<release>-sandbox`, created by the OpenShell Helm chart, which is why the release name must contain `openshell` and why the SPIFFE ID is derived in `scripts/env.sh` (`AGENT_SPIFFE_ID`) rather than typed. The OpenShell gateway holds a second badge, `.../sa/agentsec-openshell` (`BROKER_SPIFFE_ID`). Neither pod asked for its name: SPIRE read the namespace and ServiceAccount off the pod and filled in the template from the default `ClusterSPIFFEID`.

What the supervisor fetches when it is about to talk to Keycloak, with the audience fixed to the realm issuer because that is who will verify it:

```json
{
  "aud": ["https://sso.apps.ocp.<cluster>.example.com/realms/agentsec"],
  "exp": "<iat + 5 minutes>",
  "iat": "<now>",
  "iss": "https://spire-oidc.apps.ocp.<cluster>.example.com",
  "sub": "spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"
}
```

This badge never leaves the pod except as a client assertion to Keycloak, and the agent process cannot read it: only the supervisor holds the Workload API socket.

## Token 2: the intermediate token, the addressed ticket

The gateway holds the operator's authorisation but is not the agent; the sandbox is the agent but holds no authorisation. The first exchange bridges them. The gateway, proving itself with **its** badge, asks Keycloak for a token that carries the human and is addressed to one specific sandbox:

```json
{
  "sub": "36ab0cac-a4ee-4c8f-ad70-a06f3ff2fa23",
  "azp": "delegation-broker",
  "aud": "spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"
}
```

`aud` is this token's entire job. It is why only the holder of that sandbox's badge can complete the second exchange, and why a second sandbox cannot use a ticket addressed to the first. It is consumed immediately and never stored.

## Token 3: the access token the gateway sees, the ticket

The supervisor trades the intermediate token, signing with the **sandbox's** badge, and Keycloak issues the token that is actually placed on the tool call. This one was minted on the test cluster by running both exchanges by hand with real badges fetched from the Workload API; hostnames generalised, nothing else changed:

```json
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
  "groups": ["operators"],
  "resource_access": {
    "agentsec-agentops/telemetry-mcp": {
      "roles": ["tool:get_pump_status", "tool:get_all_pump_status", "tool:get_plant_safety_status",
                "tool:get_reservoir_level", "tool:get_valve_positions", "tool:get_water_quality"]
    },
    "agentsec-agentops/maintenance-mcp": {
      "roles": ["tool:search_maintenance_history", "tool:get_maintenance_record",
                "tool:list_work_orders", "tool:create_work_order", "tool:update_work_order"]
    },
    "agentsec-agentops/control-mcp": {
      "roles": ["tool:set_pump_speed", "tool:start_pump", "tool:stop_pump", "tool:open_valve",
                "tool:close_valve", "tool:dump_plant_configuration", "tool:emergency_shutdown"]
    }
  },
  "scope": "roles groups tool-get_pump_status tool-stop_pump tool-emergency_shutdown ..."
}
```

**The human is `sub` plus `preferred_username`. The agent is `azp`, and it is the sandbox's SPIFFE ID verbatim.** Those two are what the identity section exists to produce, and the gateway tests one in each of its two predicates.

### Claim by claim

| Claim | What it means | Who sets it | Who reads it here |
| --- | --- | --- | --- |
| `sub` | **the human**: the operator's user id in the realm | Keycloak, from the subject token | the provenance chain, as the fallback when there is no username |
| `preferred_username` | the same human, readable: `operator` | a mapper on the agent client; absent without one | the provenance chain, so an audit row names a person and not a UUID |
| `azp` | **the agent**: the client that signed the final exchange, which is the sandbox's SPIFFE ID | Keycloak, from the client of exchange #2 | the gateway's second predicate: `azp == $AGENT_SPIFFE_ID` |
| `resource_access` | **the permissions**: one entry per MCP server, each with its `tool:*` roles | Keycloak: the operator's roles **intersected** with the agent client's `tool-*` scopes | the gateway's first predicate: `'tool:' + <tool> in resource_access[<server>].roles` |
| `aud` | who this token is for: the MCP Gateway's URL | an audience mapper on the agent client | Authorino, to refuse a token minted for something else |
| `iss` | the realm | Keycloak | Authorino, to fetch the realm's JWKS (`issuerUrl`) |
| `exp` | 30 minutes (`accessTokenLifespan`) | Keycloak | Authorino |
| `jti` | the id of **this minted token**, not of this call | Keycloak | the provenance record, to say which credential acted |
| `scope` | the agent's delegable set, one `tool-<name>` per tool | the agent client's default client scopes | nothing at request time: it is what *produced* `resource_access` |
| `groups` | the human's realm groups | the `groups` client scope | not used by this manual's policy |

Three things in that token that catch people out:

* **`azp` is a SPIFFE ID because the agent client's id in Keycloak *is* that SPIFFE ID.** OpenShell addresses the intermediate token to the supervisor's SVID subject, and Keycloak resolves the final exchange's client from that audience. The name was forced by the mechanism, not chosen for style.
* **`resource_access` is an intersection, computed by Keycloak.** Revoke a role from the operator and it is gone from the next mint; detach a `tool-*` scope from the agent client and it is gone while the operator keeps it. Neither side alone can widen it.
* **`exp` is not the revocation window.** The supervisor caches this token for `cache_ttl_seconds` (300), so a revoked role keeps working for at most five minutes, or until a re-stamp drops the cache ([Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}})).

## Which claim answers which question {#claim-questions}

| The question | The claim | In which token |
| --- | --- | --- |
| Which software is calling? | `sub` | the JWT-SVID |
| Is this badge meant for me? | `aud` | the JWT-SVID |
| Which sandbox may finish the exchange? | `aud` | the intermediate token |
| Which human is this for? | `sub`, `preferred_username` | the access token |
| Which agent is acting for them? | `azp` | the access token |
| May this tool be called? | `resource_access` | the access token |
| Which minted credential acted? | `jti` | the access token |
| How long is any of it good for? | `exp`, and the supervisor's cache | all three |

> [!NOTE]
> `sub` means two different things in the two families, which is the single most common confusion here. In a **JWT-SVID**, `sub` is the *workload*. In the **access token**, `sub` is the *human* and the workload appears as `azp`. The same SPIFFE ID is therefore `sub` in one token and `azp` in the other, and the gateway's policy reads the second.

## What is still missing: the `act` claim {#act-claim}

RFC 8693 defines a claim for exactly what this manual does, and nothing here uses it yet.

In a delegation exchange the standard way to record "B is acting for A" is the **`act`** claim: `sub` stays the human, and `act` holds the acting party, nested so a chain of actors can be read back in order. It is produced when the exchange is given an `actor_token` alongside the subject token.

RHBK 26.4 implements the *standard* token exchange but not delegation: there is no `actor_token`, and no `act` appears in the issued token. Delegation needs Keycloak 26.8 or later, a preview feature, and fine-grained admin permissions v2. So this manual carries the agent in `azp` instead, which works because the agent *is* the client that signed the last exchange.

Two consequences worth knowing before building on this:

* **`azp` holds exactly one actor.** A chain of three, say a human, an orchestrator and a sub-agent, cannot be expressed in it. With `act` it would be a nested structure.
* **The manual's own actor record is already shaped like `act`.** The gateway writes `x-agent-actor` as an ordered chain, `[{role: subject, sub: operator}, {role: agent, sub: spiffe://...}]`, rather than as two flat fields. When `act` becomes available only the expression that builds that header changes; the access log, the collector, the trace tags and every consumer stay as they are ([The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}})).

## X.509-SVID, for contrast

The same SPIFFE ID, in the URI SAN of a certificate instead of a JWT claim:

```text
Subject: O=SPIRE, C=US
X509v3 Subject Alternative Name: URI:spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
Validity: 1h (defaultX509Validity)
```

Better than a JWT for proof of possession, since it is mTLS and a stolen certificate without its key is useless. It needs end-to-end TLS to the verifier, which is hard through an OpenShift Route in front of Keycloak. Native X.509-SVID client authentication in Keycloak is still an open upstream issue.

## Why not `private_key_jwt`

RFC 7523 client assertions want `iss == sub == client_id`. A JWT-SVID has `sub = spiffe://...` and `iss = https://spire-oidc...`, which do not match, and Keycloak also tracks `jti`, which SVIDs do not carry. The way out is Keycloak's **federated client authentication** (`federated-jwt`), which validates a JWT-SVID against a SPIFFE bundle. On RHBK 26.4 the client must still be *named* by its SPIFFE ID (`jwt.credential.sub` equals the client id) which, for the agent client, is what the `azp` predicate relies on anyway. Details in [Keycloak's trust]({{< relref "agent-security/reference/keycloak-trust" >}}).

> [!NOTE]
> Reproducing an exchange by hand has one subtlety: with `federated-jwt` you send **no** `client_id`. Keycloak resolves the client from the assertion's `sub`, and passing `client_id=delegation-broker` fails with `client_id parameter does not match sub claim`.

## The values in this manual

| Claim | Value |
| --- | --- |
| SVID `sub` (sandbox) | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox` (`AGENT_SPIFFE_ID`) |
| SVID `sub` (OpenShell gateway) | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell` (`BROKER_SPIFFE_ID`) |
| SVID `aud` | the realm issuer URL, fixed by OpenShell for `jwt-spiffe` |
| SVID `iss` | `https://spire-oidc.<domain>` (= `SpireServer.jwtIssuer`) |
| Access token `sub` / `preferred_username` | the operator's uuid / `operator` |
| Access token `azp` | the sandbox SPIFFE ID above (it is the agent client's id) |
| Access token `aud` | the MCP Gateway URL, from an audience mapper on the agent client |
| Access token `resource_access` | the operator's `tool:*` roles ∩ the agent's `tool-*` scopes |
