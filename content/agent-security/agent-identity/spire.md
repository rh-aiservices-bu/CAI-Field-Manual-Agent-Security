---
title: "SPIRE via Zero Trust Workload Identity Manager"
description: "Install SPIRE with Red Hat's operator, publish its keys on a URL, and fetch a badge from a test pod."
weight: 31
linkTitle: "SPIRE"
---

Install SPIRE with Red Hat's operator, publish its keys on a URL, and fetch a badge from a test pod.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

SPIFFE is a standard for naming workloads, and SPIRE is the software that issues the documents proving a name. The name has a fixed shape, `spiffe://<trust domain>/ns/<namespace>/sa/<serviceaccount>`, and the document is called an SVID: a short-lived certificate or token signed by SPIRE.

In the airport picture, SPIRE's server is the passport office and the SPIRE agent on every node is a consulate. A pod never fills in a form. It asks the consulate on its own node, over a socket mounted into the pod, and the consulate *looks* at who is asking - which pod, which ServiceAccount - and hands over the badge that matches. That look is called attestation, and it is the whole point: there is no secret to distribute, nothing to leak, and a badge issued to one pod is useless to another.

One more piece makes this useful outside the SPIFFE world. SPIRE's OIDC discovery provider publishes the public keys on an ordinary URL, so anything that can verify an OpenID Connect token - Keycloak, in the next chapter - can verify a badge without knowing what SPIFFE is.

![What the five CRs run](images/spire-crs.svg)

Red Hat's Zero Trust Workload Identity Manager (ZTWIM) installs all of it as five custom resources, each a cluster singleton that must be named `cluster`. This page applies them in order and fetches one badge by hand to see what it looks like.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Zero Trust Workload Identity Manager | 1.1.3 (`stable-v1`) | Pinned `startingCSV`, Manual approval. |
| SPIRE (shipped by the operator) | server, agent, CSI driver, OIDC discovery provider | Trust domain `agentops.lab`; JWT-SVIDs live 5 minutes, X.509-SVIDs 1 hour. |
| `spire-agent` test image | `ghcr.io/spiffe/spire-agent:1.12.4` | Only for the test pod; distroless, so the pod runs the binary directly. |
| Validation status | operator and CRs **not executed** on the shared test cluster (ZTWIM already ran there): manifests compared with the live CRs field by field; the SVID test pod **was executed** 2026-12-02 | The from-zero install runs on a fresh cluster before publication. |

## Prerequisites

* [Before You Start]({{< relref "agent-security/before-you-start" >}}): `scripts/env.sh` sourced, logged in as `cluster-admin`, a default StorageClass (the server keeps its database on a 2 Gi volume).
* Nothing from the other sections. SPIRE is independent of OpenShell and Keycloak; the next chapter connects them.

## Installation

### Step 1: Install the operator

```sh
oc apply -k manifests/c1-spire/operator
scripts/approve-installplans.sh manifests/c1-spire/pins.txt
```

The Subscription is pinned to `zero-trust-workload-identity-manager.v1.1.3` with `installPlanApproval: Manual`; the script approves the one InstallPlan whose CSV is in `pins.txt` and refuses anything else.

Verify:

```sh
oc get csv -n zero-trust-workload-identity-manager
```

Expected output:

```text
NAME                                          DISPLAY                                 VERSION   PHASE
zero-trust-workload-identity-manager.v1.1.3   Zero Trust Workload Identity Manager    1.1.3     Succeeded
```

### Step 2: Apply the five CRs, in order

The files are numbered. Apply each and wait for its condition before the next: the agent needs the server, the CSI driver needs the agent, and the discovery provider needs all three.

```sh
for f in manifests/c1-spire/instance/*; do scripts/render.sh "$f" | oc apply -f -; done
```

What each one says:

| CR | The decision it records |
| --- | --- |
| `ZeroTrustWorkloadIdentityManager` | `trustDomain: agentops.lab`. Fixed on purpose, not derived from the cluster domain: the trust domain is part of every identity, and an identity that changed with the cluster would invalidate every Keycloak client id and policy predicate built on it. |
| `SpireServer` | `jwtIssuer: https://spire-oidc.<domain>`, RSA-2048 CA valid 24 h, JWT-SVIDs 5 minutes, X.509 1 hour, sqlite datastore on a 2 Gi volume. Durations are spelled `5m0s`, the way the operator normalises them. |
| `SpireAgent` | Node attestation by projected ServiceAccount token (`k8sPSAT`), workload attestation by the Kubernetes attestor. |
| `SpiffeCSIDriver` | `csi.spiffe.io`: how a pod receives the Workload API socket as a volume. |
| `SpireOIDCDiscoveryProvider` | The same `jwtIssuer`, with a managed Route at that host. |

Verify:

```sh
oc get zerotrustworkloadidentitymanager,spireserver,spireagent,spiffecsidriver,spireoidcdiscoveryprovider cluster
oc get pods -n zero-trust-workload-identity-manager
```

Expected output (a six-node cluster; one agent and one CSI driver pod per node):

```text
NAME                                                     READY   PHASE
spire-agent-g5chl                                        true    Running
spire-agent-jbhdf                                        true    Running
spire-agent-p2rn8                                        true    Running
spire-agent-pmjhr                                        true    Running
spire-agent-vgg2p                                        true    Running
spire-agent-wmngj                                        true    Running
spire-server-0                                           true,true   Running
spire-spiffe-csi-driver-58w9w                            true,true   Running
spire-spiffe-csi-driver-c9w49                            true,true   Running
spire-spiffe-csi-driver-f56qg                            true,true   Running
spire-spiffe-csi-driver-jsk9f                            true,true   Running
spire-spiffe-csi-driver-mwwbs                            true,true   Running
spire-spiffe-csi-driver-zntht                            true,true   Running
spire-spiffe-oidc-discovery-provider-54b7bfdbf8-mggpc    true    Running
zero-trust-workload-identity-manager-controller-manager-59mdkwm   true   Running
```

The operator also creates two `ClusterSPIFFEID` objects. The default one is a fallback that selects every namespace except its own and names each pod `spiffe://agentops.lab/ns/<namespace>/sa/<serviceaccount>`. Nothing in this manual adds a `ClusterSPIFFEID`: the default template is exactly the name the next chapter needs.

### Step 3: Check the public side

```sh
source scripts/env.sh
curl -sk "https://${SPIRE_OIDC_HOST}/.well-known/openid-configuration" | jq .
curl -sk "${SPIRE_BUNDLE_ENDPOINT}" | jq '.keys | length'
```

Expected output:

```text
{
  "issuer": "https://spire-oidc.apps.ocp.<cluster>.example.com",
  "jwks_uri": "https://spire-oidc.apps.ocp.<cluster>.example.com/keys",
  "authorization_endpoint": "",
  "response_types_supported": [
    "id_token"
  ],
  "subject_types_supported": [
    "public"
  ],
  "id_token_signing_alg_values_supported": [
    "RS256",
    ...
  ]
}
3
```

The `issuer` must equal the `jwtIssuer` in both CRs, character for character. See [Issue 2](#issue-2) for what happens when it does not.

## Verification

Fetch a badge from a pod that was given nothing but the socket. The test pod has a `csi.spiffe.io` volume and two containers that each run `spire-agent api fetch`, one for the X.509-SVID and one for a JWT-SVID with a test audience.

```sh
scripts/render.sh manifests/c1-spire/test/svid-test-pod.yaml.tmpl | oc apply -f -
oc wait pod/svid-test -n "$NS" --for=jsonpath='{.status.phase}'=Succeeded --timeout=120s
oc logs svid-test -n "$NS" -c x509
```

Expected output:

```text
Received 1 svid after 1.006303112s

SPIFFE ID:		spiffe://agentops.lab/ns/agentsec-agentops/sa/default
Hint:			default
SVID Valid After:	2026-12-02 20:31:41 +0000 UTC
```

The name is the pod's namespace and ServiceAccount. Nobody told the pod who it was. Now the JWT:

```sh
oc logs svid-test -n "$NS" -c jwt | awk '/^token\(/{getline; print; exit}' | tr -d ' \t' | scripts/decode-jwt.sh
```

Expected output:

```text
header: {"alg": "RS256", "kid": "NQu5anYhpnO766Wyaur4dsa5ZftFVCsm", "typ": "JWT"}
{
  "aud": [
    "agent-security-test"
  ],
  "exp": "1796243831 (2026-12-02T20:37:11Z)",
  "iat": "1796243531 (2026-12-02T20:32:11Z)",
  "iss": "https://spire-oidc.apps.ocp.<cluster>.example.com",
  "sub": "spiffe://agentops.lab/ns/agentsec-agentops/sa/default"
}
```

Five minutes from `iat` to `exp`; `iss` is the discovery provider; `sub` is the SPIFFE ID. The `kid` is one of the three keys at `/keys`, which is how Keycloak will verify it. Clean up:

```sh
oc delete pod svid-test -n "$NS"
```

> [!NOTE]
> The test pod waits 20 seconds before fetching. A pod's registration entry reaches the agent on its node a few seconds after the pod appears; fetching earlier answers `PermissionDenied: no identity issued`. The OpenShell gateway and supervisor retry on their own, so this only matters for a one-shot test.

## Issue 1: The operator's default discovery Route host is longer than DNS allows {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/ztwim-managed-route-host-length.md)).
**Status:** Worked around by naming the issuer host ourselves.

### Symptoms

With `managedRoute: true` and a `jwtIssuer` derived from the operator's default naming, the deployment and Service come up but the Route never does. `oc get spireoidcdiscoveryprovider cluster -o yaml` shows `RouteAvailable: False`, `ManagedRouteCreationFailed`, with `spec.host: Invalid value`.

### Diagnosis

```sh
oc get spireoidcdiscoveryprovider cluster -o jsonpath='{.spec.jwtIssuer}{"\n"}'
```

The default host, `spire-spiffe-oidc-discovery-provider-zero-trust-workload-identity-manager.<domain>`, puts a 73-character label in front of the domain. DNS labels cap at 63.

### Workaround

`scripts/env.sh` sets `SPIRE_OIDC_HOST=spire-oidc.<domain>` and both CRs use it. Pick any short label that is free on your cluster.

> [!NOTE]
> Cost: none, once named. The name is part of every token's `iss`, so change it before anything verifies a badge, not after.

## Issue 2: A jwtIssuer mismatch fails silently {#issue-2}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/ztwim-jwtissuer-mismatch-silent.md)).
**Status:** Avoided by deriving both values from one variable.

### Symptoms

Every verification of a JWT-SVID by a third party fails with what looks like a key problem (`unknown key id`, `signature verification failed`), while SPIRE itself reports healthy.

### Diagnosis

```sh
oc get spireserver cluster -o jsonpath='{.spec.jwtIssuer}{"\n"}'
oc get spireoidcdiscoveryprovider cluster -o jsonpath='{.spec.jwtIssuer}{"\n"}'
curl -sk "https://${SPIRE_OIDC_HOST}/.well-known/openid-configuration" | jq -r .issuer
```

All three must be identical. The server writes `jwtIssuer` into every token's `iss`; the discovery document advertises its own; a verifier compares them and rejects the token when they differ. Neither CR reports the mismatch.

### Workaround

Both CRs in `manifests/c1-spire/instance/` take the host from `SPIRE_OIDC_HOST`; there is no second place to type it.

> [!NOTE]
> Cost: none. The cost is only paid when the two drift.

## Next step

[Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) gives the OpenShell gateway and the sandbox badges of their own, teaches Keycloak to trust SPIRE's keys, and replaces the agent's password with a token exchange.
