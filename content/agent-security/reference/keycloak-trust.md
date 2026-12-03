---
title: "Keycloak's Trust"
description: "Who verifies whom with which key, how Keycloak accepts a SPIRE badge as a client credential, the version status of that feature, and the three things that cost a session each."
weight: 85
---

Who verifies whom with which key, how Keycloak accepts a SPIRE badge as a client credential, the version status of that feature, and the three things that cost a session each.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

There are two roots of trust in this manual. SPIRE signs *workload* identity: "this is the sandbox". Keycloak signs *user* identity and permissions: "the operator, who may call these tools". Keycloak is the bridge: it accepts a SPIRE-signed SVID as a client's proof and mints its own token that names both. The gateway's Authorino only ever has to trust Keycloak. This page maps who trusts whom, and documents how Keycloak's SPIFFE support actually behaves on the version this manual uses.

![Trust map](images/trust-map.svg)

## Version Notes

| Component | Described here |
| --- | --- |
| Red Hat build of Keycloak | 26.4.18, with `features.enabled: [spiffe, client-auth-federated]` on the Keycloak CR |
| Upstream Keycloak | 26.4 to 26.8 version map below |

## The trust map in one table

| Verifier | Verifies | Using | Configured where |
| --- | --- | --- | --- |
| SPIRE Server | the SPIRE Agent (node) | Kubernetes TokenReview on the agent's PSAT | `SpireAgent.nodeAttestor.k8sPSATEnabled` |
| SPIRE Agent | the workload (pod) | kernel peer PID plus kubelet pod info, as selectors | `SpireAgent.workloadAttestors.k8sEnabled` plus `ClusterSPIFFEID` |
| OpenShell gateway | the supervisor's JWT-SVID | its own trust bundle (same trust domain) | the gateway's Workload API socket |
| **Keycloak** | **a JWT-SVID as client authentication** | **SPIRE's JWKS** (the bundle endpoint) | the `spiffe` identity provider plus a client with `federated-jwt` |
| MCP Gateway (Authorino) | the Keycloak access token | the realm's JWKS (`issuerUrl`) | `manifests/b3-gate/*.yaml.tmpl` |

## Keycloak's SPIFFE support: the real status

Upstream issue #41907 ("Support authenticating clients with SPIFFE/SPIRE") was closed as a duplicate of epic #42634, "Federated client authentication". What shipped:

| Version | What |
| --- | --- |
| 26.4.0 | `spiffe` identity provider plus `federated-jwt` client authenticator, both **preview**, each behind its own feature flag |
| 26.5 | single flag `--feature-spiffe=enabled`. The identity provider's key `issuer` renamed to `trustDomain`. The client id *no longer has to equal* the SVID's `sub` (a separate "Federated subject" field) |
| 26.6.0 | federated client authentication for OIDC identity providers and Kubernetes ServiceAccounts becomes **supported**. **SPIFFE stays preview** (the IETF draft is not final) |
| 26.8.x | SPIFFE still preview; #46977 tracks "supported" for 27.0; X.509-SVID client authentication (#49833) open |
| **RHBK 26.4** | the release notes list "Federated client authentication and SPIFFE trust relationship provider" as **Technology Preview**; clients "authenticate with SPIFFE JWT SVIDs" |
| **RHBK 26.6** | federated client authentication supported for OIDC identity providers and Kubernetes ServiceAccounts; SPIFFE **not named as supported**, same as upstream |

This manual pins RHBK 26.4 because that is where everything was verified; see the [Keycloak chapter]({{< relref "agent-security/user-permissions/keycloak" >}}).

## How you configure it

1. Enable the features on the Keycloak CR: `spec.features.enabled: [spiffe, client-auth-federated]`. Changing them restarts Keycloak. The manual's CR has them from day one (`manifests/b1-keycloak/instance/keycloak.yaml.tmpl`); `scripts/keycloak-enable-features.sh` adds them to an existing instance.
2. An **identity provider** of type `spiffe` in the realm, with the trust domain and the bundle endpoint `https://spire-oidc.<domain>/keys`.
3. A **client** with `clientAuthenticatorType: federated-jwt`, `jwt.credential.issuer` = the identity provider's alias, and `jwt.credential.sub` = the workload's SPIFFE ID.
4. The workload asks SPIRE for a JWT-SVID with `aud` = the realm issuer URL.
5. The token request:

```http
POST /realms/agentsec/protocol/openid-connect/token
grant_type=urn:ietf:params:oauth:grant-type:token-exchange   # or client_credentials
client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-spiffe
client_assertion=<JWT-SVID>
subject_token=<the token being exchanged>
```

`scripts/apply-realm-identity.sh` does steps 2 and 3 through the admin REST API, because a `KeycloakRealmImport` applies once and cannot carry a delta to an existing realm.

### Validation rules Keycloak applies

* The signature, with the identity provider's keys (SPIRE's JWKS).
* `iss` must match the identity provider. Exception: if `sub` is a `spiffe://` URI and `iss` is missing, the scheme and authority of `sub` are used.
* `aud`, a single value, must equal the realm issuer URL.
* `exp` is required. `jti` is required unless the identity provider allows re-use, which SPIFFE does, because JWT-SVIDs are cached and re-used.
* One unique SPIFFE ID per client per realm.

## The three things that cost a session each

1. **On 26.4 the trust domain goes in the identity provider's `issuer` key, not `trustDomain`.** `SpiffeIdentityProviderConfig.getTrustDomain()` reads `ISSUER`; anything else is rejected with 400 "Invalid trust domain name", and the value must match `^spiffe://[a-z0-9.\-_]*$`.
2. **The `federated-jwt` execution lands in the built-in `clients` flow only for realms created while the feature is on.** The admin API refuses to add an execution to a built-in flow afterwards ("It is illegal to add execution to a built in flow"). A realm created before the flags were set needs the flow copied, extended and rebound, which is what `scripts/apply-realm-identity.sh` does; both paths end up equivalent.
3. **The `iss` worry did not materialise.** ZTWIM's JWT-SVIDs carry `iss = https://spire-oidc.<domain>`, and Keycloak accepted them against an identity provider keyed by the `spiffe://agentops.lab` trust domain.

## The two clients, as built

Both are `federated-jwt` clients in the realm, created by `scripts/apply-realm-identity.sh`:

| Client | Bound to | `fullScopeAllowed` | Why |
| --- | --- | --- | --- |
| `delegation-broker` | the OpenShell gateway's SPIFFE ID, `spiffe://agentops.lab/ns/<namespace>/sa/<release>` | true | It exchanges the stored operator token for the intermediate token whose audience is the sandbox's SPIFFE ID. One gateway brokers for any number of users; it is emphatically not "the agent" |
| the agent client, whose id **is** `spiffe://agentops.lab/ns/<namespace>/sa/<release>-sandbox` | the sandbox's SPIFFE ID | **false** | With no scope mappings of its own its baseline is zero roles; the default `tool-<name>` client scopes attached to it are the agent's *delegable set*, intersected at mint time with what the operator holds. Because its id is the `azp` of the final token, this is the value the gateway's predicate asserts |

Two mappers matter and were both learned the hard way: the public client needs an audience mapper naming `delegation-broker` (RFC 8693 requires the requesting client to be in the subject token's `aud`), and the agent client needs its own `preferred_username` and audience mappers, because mappers are per client and the final token is issued *for* the agent client.

## The alternatives people used before native support

| Approach | How | Pros | Cons |
| --- | --- | --- | --- |
| `private_key_jwt` plus a JWKS URL | "Signed JWT" authenticator, `jwks.url` pointing at SPIRE's `/keys`, assertion type `jwt-bearer` | Works on any Keycloak | RFC 7523 wants `iss == sub == client_id`; the SVID's `iss` is a URL. Keycloak also tracks `jti`, and SVIDs have none |
| A custom SPI (`client-spiffe-jwt`, Christian Posta) | A custom authenticator jar on Keycloak 26.2 | Clean; the issued token has `azp` = the SPIFFE ID | A custom jar in Keycloak. Superseded by native `federated-jwt` |
| mTLS `tls_client_auth` with an X.509-SVID | The "X509 Certificate" authenticator, RFC 8705 | Proof of possession, SPIRE's primary credential | TLS must reach Keycloak end to end, which an OpenShift Route breaks. Native X.509-SVID support is still open |
