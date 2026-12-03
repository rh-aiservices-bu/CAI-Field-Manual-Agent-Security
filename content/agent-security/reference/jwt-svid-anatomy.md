---
title: "JWT-SVID Anatomy"
description: "What is inside a JWT-SVID claim by claim, who sets each claim, how a verifier checks it, and how it differs from the Keycloak token the gateway actually sees."
weight: 84
---

What is inside a JWT-SVID claim by claim, who sets each claim, how a verifier checks it, and how it differs from the Keycloak token the gateway actually sees.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A **JWT-SVID** is an ordinary JWT (header, payload, signature) signed by the SPIRE Server, where **`sub` is the SPIFFE ID** of the workload. It is short-lived and valid only for the audience it was requested for. It says *which software this is* and nothing else: no roles, no username, no permissions. This page takes one apart.

![Anatomy of a JWT-SVID](images/jwt-svid-card.svg)

## A real one, decoded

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

Five minutes between `iat` and `exp`. The audience is whatever the caller asked for; the subject is whatever SPIRE decided the caller *is*.

## Claim by claim

| Claim | Required by the SPIFFE spec | Meaning | Who sets it |
| --- | --- | --- | --- |
| `sub` | **yes** | The SPIFFE ID. The *only* identity in the token | SPIRE, from the matched registration entry. The workload cannot choose it |
| `aud` | **yes** | Who may accept this token. Verifiers **must** reject tokens without their own audience | The workload, when calling `FetchJWTSVID(audience=...)`. OpenShell fixes it to the realm issuer URL (`jwt_svid_audience`) |
| `exp` | **yes** | Expiry. Short by design: five minutes here | SPIRE |
| `iat` | optional | Issued at | SPIRE |
| `iss` | optional in the spec | The issuer URL. ZTWIM sets it to `SpireServer.jwtIssuer`, so OIDC verifiers can find `/.well-known/openid-configuration` | SPIRE |
| `kid` (header) | **yes** | Key id, to pick the right public key from the JWKS | SPIRE |
| extra claims | no | SPIRE can add custom claims through a CredentialComposer plugin | SPIRE configuration |

**What is not there:** no roles, no scopes, no username, no `azp`, no `jti`. A JWT-SVID says *which workload* this is, nothing about *what it may do* or *on behalf of whom*. Permissions come from the relying party: Keycloak roles here, Authorino rules at the gateway.

## How a verifier checks it

1. Read `kid` from the header.
2. Fetch the JWKS: from the trust bundle, or via OIDC: `iss` plus `/.well-known/openid-configuration` gives `jwks_uri`, served by `spire-spiffe-oidc-discovery-provider`. On the test cluster the JWKS held three keys.
3. Verify the signature with the key whose `kid` matches.
4. `exp` is in the future (allowing small clock skew).
5. `aud` contains *my* identifier. This is the critical one: it stops a token minted for Keycloak from being replayed against something else.
6. `sub` is a SPIFFE ID I trust: an exact match, or a prefix such as `spiffe://<td>/ns/agentsec-agentops/`.

## The JWT-SVID next to the Keycloak token

Both are JWTs. They answer different questions, which is why the gateway never sees the SVID.

| | Keycloak token (what the gateway sees) | JWT-SVID (what Keycloak sees) |
| --- | --- | --- |
| Issuer | the realm, `https://sso.<domain>/realms/agentsec` | SPIRE, `https://spire-oidc.<domain>` |
| `sub` | the operator's user id | the pod's SPIFFE ID |
| `preferred_username` | `operator` | absent |
| `aud` | the MCP Gateway URL | the realm issuer URL |
| `azp` | `mcp-gateway` (password grant) or the sandbox's SPIFFE ID (exchanged) | absent |
| Roles | `resource_access`: one client per MCP server, `tool:*` roles | none |
| How obtained | password grant, or the two-stage exchange | attested by the SPIRE agent, no secret |
| Lifetime | 1800 seconds (`accessTokenLifespan`) | 300 seconds |

* JWT-SVID: *which software is this?* (workload identity)
* Keycloak token: *what may it do, and for whom?* (authorisation plus user identity)

So the JWT-SVID is used to **authenticate the agent to Keycloak**, in place of a client secret, and Keycloak returns a token that carries both the user (`sub`) and the agent (`azp`). That is [the token flow]({{< relref "agent-security/reference/token-flow" >}}).

### The real values in this manual

| Claim | Value |
| --- | --- |
| SVID `sub` (sandbox) | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox` |
| SVID `sub` (OpenShell gateway) | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell` |
| SVID `aud` | the realm issuer URL, fixed by OpenShell for `jwt-spiffe` |
| SVID `iss` | `https://spire-oidc.<domain>` (= `SpireServer.jwtIssuer`) |
| Exchanged token `sub` / `preferred_username` | the operator's uuid / `operator` |
| Exchanged token `azp` | the sandbox SPIFFE ID above (it is the agent client's id) |
| Exchanged token `aud` | the MCP Gateway URL, from an audience mapper on the agent client |
| Exchanged token `resource_access` | the operator's `tool:*` roles ∩ the agent's `tool-*` scopes |

## X.509-SVID, for contrast

Same SPIFFE ID, in the URI SAN of a certificate:

```text
Subject: O=SPIRE, C=US
X509v3 Subject Alternative Name: URI:spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
Validity: 1h (defaultX509Validity)
```

Better than a JWT for proof of possession (it is mTLS, so a stolen certificate without the key is useless), but it needs end-to-end TLS to the verifier, which is hard through an OpenShift Route in front of Keycloak. Native X.509-SVID client authentication in Keycloak is still an open upstream issue.

## The gotcha with `private_key_jwt`

RFC 7523 client assertions want `iss == sub == client_id`. A JWT-SVID has `sub = spiffe://...` and `iss = https://spire-oidc...`; they do not match, and Keycloak also tracks `jti`, which SVIDs do not carry. The way out is Keycloak's **federated client authentication** (`federated-jwt`), which knows how to validate a JWT-SVID against a SPIFFE bundle. On RHBK 26.4 the client still has to be *named* by its SPIFFE ID (`jwt.credential.sub` equals the client id), which, for the agent client, is what the `azp` predicate relies on anyway. Details in [Keycloak's trust]({{< relref "agent-security/reference/keycloak-trust" >}}).
