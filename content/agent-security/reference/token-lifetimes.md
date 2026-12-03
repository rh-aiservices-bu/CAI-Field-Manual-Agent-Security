---
title: "Token Lifetimes"
description: "Every credential in the system, what it is for, how long it lives, and what renews it."
weight: 88
---

Every credential in the system, what it is for, how long it lives, and what renews it.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Short lifetimes are the main defence of a bearer token: a stolen one is useful only until it expires. But every short lifetime needs something that renews it, and every renewal is a place things can go wrong. This table is the inventory, verified on the test cluster on 2026-12-02.

## The inventory

| Credential | Held by | Purpose | Lifetime | Renewed by | Where it is set |
| --- | --- | --- | --- | --- | --- |
| **JWT-SVID** (sandbox, OpenShell gateway, any pod with the CSI volume) | the workload's supervisor process | proves *which workload* this is to Keycloak | **5 min** | SPIRE agent, on each fetch (rotated before expiry) | `SpireServer.defaultJWTValidity: 5m0s` |
| **X.509-SVID** | the same | mTLS between SPIFFE-aware services (not used on this manual's path) | 1 h | SPIRE agent | `SpireServer.defaultX509Validity: 1h0m0s` |
| SPIRE CA | the SPIRE server | signs SVIDs | 24 h | SPIRE server, rotated | `SpireServer.caValidity: 24h0m0s` |
| **The operator's token** (password grant) | the OpenShell gateway, as the provider's `operator_token`; in the gate-on-the-user section, the sandbox itself | the human's authorisation, the subject of the exchange | **30 min** | the `operator-token-restamp` Deployment, every **15 min** (and the role watch on any role change); in the gate section, the image's refresher every 5 min | realm `accessTokenLifespan: 1800`; `RESTAMP_SECONDS=900` |
| Intermediate token | the OpenShell gateway, then the supervisor, for milliseconds | voucher for one sandbox | 30 min | not renewed; minted per exchange | realm `accessTokenLifespan` |
| **The exchanged (final) token** | the supervisor's cache; placed on requests to the MCP Gateway | names the operator and the agent; what the gateway checks | 30 min, **cached 5 min** | the supervisor mints a new one when the cache expires or the provider revision changes | realm `accessTokenLifespan`; profile `cache_ttl_seconds: 300` |
| Keycloak realm admin token | `scripts/kc-tool-role.sh`, `scripts/apply-realm-identity.sh`, the role watch | realm administration | 30 min (realm default) | fetched per invocation | realm `accessTokenLifespan` |
| OpenShell gateway-minted sandbox JWT | the supervisor | authenticates the supervisor to the OpenShell gateway | 1 h | the supervisor, through the bootstrap exchange | chart `server.sandboxJwt.ttlSecs: 3600` |
| Projected ServiceAccount token (sandbox pod) | the kubelet writes it into the pod | the one-time bootstrap exchange above | 1 h | the kubelet | chart `server.sandboxJwt.k8sSaTokenTtlSecs: 3600` |
| Projected ServiceAccount token (collector pod) | the collector's `bearertokenauth` extension | authenticates the provenance collector to MLflow | 1 h | the kubelet; the extension re-reads the file on change | Kubernetes default |
| **The agent's MLflow token** | the sandbox, as a static file in the exporter config | authenticates the agent's own traces to MLflow | **8760 h** (one year, if the cluster honours it) | nobody: re-mint with `scripts/mlflow-sandbox-token.sh` and re-upload | `MLFLOW_TOKEN_DURATION` |
| OpenShell mTLS certificates (server, client, CA) | the OpenShell gateway, the CLI pod, the agent relay, the keepers | the CLI's and relays' authentication to the gateway | years | the chart's certgen hook at install | chart defaults |
| Keycloak serving certificate | Keycloak | TLS on the Route and in-cluster | 2 years | the service-ca operator, rotated | Service annotation |
| The model API key | the OpenShell gateway's encrypted store (provider `model`) | the agent's model calls, placed at egress | as long as your provider says | you, with `scripts/seed-model-provider.sh` | - |
| The operator's and realm admin's passwords | Secrets `operator-credentials`, `realm-admin-credentials`, read by the keepers | the password grants above | until changed | you | created by the chapters with `oc create secret` |

## What follows from the numbers

* **Revocation lag is the cache, not the token.** A role revoked in Keycloak stops working when the supervisor mints a fresh exchanged token, which happens at the latest after 5 minutes, or immediately after a re-stamp. That is why the role watch exists.
* **The re-stamp interval must sit well inside the operator token's lifetime.** 15 minutes against 30: a broker-only credential cannot refresh itself, and if the re-stamp Deployment is down for more than 30 minutes every exchange fails until it is back.
* **The agent's MLflow token is the one long-lived secret in the box.** It can only create and update experiments in one workspace, and it is the price of a sandbox that cannot rotate a file. Shorten `MLFLOW_TOKEN_DURATION` and re-upload if that is too long for you.
* **Everything SPIFFE is minutes.** Nothing to distribute, nothing worth stealing for long.
