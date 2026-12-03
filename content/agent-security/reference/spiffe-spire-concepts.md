---
title: "SPIFFE and SPIRE"
description: "Workload identity from zero: the trust domain, the SPIFFE ID, the two kinds of SVID, and why attestation cannot be faked from inside a container."
weight: 81
---

Workload identity from zero: the trust domain, the SPIFFE ID, the two kinds of SVID, and why attestation cannot be faked from inside a container.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A pod needs to prove *who it is* to something else: Keycloak, a vault, another service, a cloud API. The usual way is a **secret**: a password, an API key, a client secret in a Kubernetes Secret. Secrets can be copied, leaked into git and replayed from a laptop. Whoever holds the secret *is* the workload.

SPIFFE replaces "what you **know**" (a secret) with "what you **are**" (proven by the platform you run on). This page explains the pieces with one analogy and then names them properly. The [SPIRE chapter]({{< relref "agent-security/agent-identity/spire" >}}) installs them.

![SPIRE big picture](images/spire-big-picture.svg)

## The airport analogy

| Real world | SPIFFE / SPIRE | On OpenShift |
| --- | --- | --- |
| The country | **Trust domain** | `agentops.lab` in this manual: a fixed name on purpose, not the cluster's apps domain, which changes with every rebuild |
| Passport office (central, signs passports) | **SPIRE Server** | `spire-server-0` StatefulSet |
| Consulate in every city | **SPIRE Agent** (one per node) | `spire-agent` DaemonSet |
| The counter where you queue | **Workload API** (a Unix socket) | mounted by the CSI driver; OpenShell mounts it at `/spiffe-workload-api/spire-agent.sock` |
| Your passport number and name | **SPIFFE ID** | `spiffe://<trust-domain>/ns/<namespace>/sa/<serviceaccount>`, for example `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox` |
| The physical passport | **SVID** (SPIFFE Verifiable Identity Document) | an X.509 certificate or a JWT |
| The list of passport-office stamps border guards trust | **Trust bundle** | ConfigMap `spire-bundle`, and the JWKS endpoint |
| The rules for who gets which passport | **Registration entries** | `ClusterSPIFFEID` CRs |
| Countries that accept each other's passports | **Federation** | `ClusterFederatedTrustDomain` (not used in this manual) |

The key point: **you never fill in a form with your name**. The consulate *looks at you* (attestation) and decides who you are. You cannot ask for someone else's passport.

## SPIFFE, SPIRE, ZTWIM

* **SPIFFE** is the *standard*. It defines the ID format, the SVID formats and the Workload API.
* **SPIRE** is the *reference implementation* of that standard: a server, an agent per node, and plugins.
* **ZTWIM**, Zero Trust Workload Identity Manager, is Red Hat's operator that installs and runs SPIRE on OpenShift. See [ZTWIM resources]({{< relref "agent-security/reference/ztwim-resources" >}}).

## The SPIFFE ID

```text
spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
         |trust domain|------------- workload path ------------------------|
```

It is a URI. It is *not* a secret: knowing it gives you nothing. Being able to *prove* it is the whole point. In this manual the ID is derived from the namespace and the ServiceAccount, which is why the OpenShell release name (which names the sandbox ServiceAccount) is identity, not cosmetics.

## The two kinds of SVID

| | X.509-SVID | JWT-SVID |
| --- | --- | --- |
| What | A short-lived TLS certificate plus private key | A short-lived signed JWT |
| Where the SPIFFE ID lives | The URI SAN of the certificate | The `sub` claim |
| Used for | mTLS between services | A bearer token or client assertion over HTTP, crossing proxies |
| Default lifetime in ZTWIM | `defaultX509Validity: 1h` | `defaultJWTValidity: 5m` |
| Proves possession? | Yes: the private key never leaves | No: it is a bearer token, which is why it is audience-scoped and very short-lived |
| How the other side verifies | Trust bundle (CA certificates) | JWKS (public keys) published by the OIDC Discovery Provider |

This manual uses JWT-SVIDs, because they can be sent to Keycloak as a client assertion through an OpenShift Route. Details in [JWT-SVID anatomy]({{< relref "agent-security/reference/jwt-svid-anatomy" >}}).

## Attestation: how the consulate "looks at you"

![Attestation sequence](images/attestation-sequence.svg)

Two levels, and both must pass:

1. **Node attestation**, once per node. The agent proves to the server *"I am the real agent on a real node of this cluster"*. On OpenShift ZTWIM uses **k8s PSAT** (Projected Service Account Token): the agent shows a Kubernetes-signed token, the server checks it with the Kubernetes TokenReview API. If that passes, the agent gets its own *agent SVID* plus the trust bundle.
2. **Workload attestation**, every time a workload asks. A process connects to the agent's socket. The agent asks the *kernel* which PID is on the other end, then asks the *kubelet* about that PID: which pod, namespace, ServiceAccount, labels, image. Those are the *selectors*. If they match a registration entry, the agent hands over the SVID.

The workload sends **nothing** to prove itself. No token, no password. The agent works it out from the outside. That is why you cannot fake it from inside the container, and why the [SVID test pod]({{< relref "agent-security/agent-identity/spire" >}}) in the SPIRE chapter needs nothing but the socket volume.

## The full workflow, simplified

1. The operator deploys the SPIRE Server, the Agent, the CSI driver and the OIDC provider.
2. A node starts. Its SPIRE Agent connects to the SPIRE Server.
3. *Node attestation*: the agent sends its PSAT, the server checks it.
4. The server returns an *agent SVID plus trust bundle*.
5. A pod starts and mounts the Workload API socket (CSI driver).
6. The app calls `FetchX509SVID` or `FetchJWTSVID(audience=...)` on the socket.
7. *Workload attestation*: the agent inspects the caller (pod, namespace, ServiceAccount).
8. The agent matches the selectors against the registration entries synced from the server.
9. The agent returns the *workload SVID plus trust bundle*, and rotates it before it expires.
10. The app presents the SVID to someone else, who verifies it with the trust bundle or the JWKS.

> [!NOTE]
> On the test cluster the registration entry for a new pod reached the node's agent a few seconds after the pod appeared; a fetch before that answered `no identity issued`. The test pod in the SPIRE chapter waits twenty seconds for that reason.

## Why it matters for agents

* **No secret to steal.** An agent hijacked by prompt injection cannot exfiltrate a long-lived key, because there is not one. A JWT-SVID lives for five minutes and is bound to one audience.
* **Identity is where it runs.** "This is the sandbox in `agentsec-agentops`, under ServiceAccount `agentsec-openshell-sandbox`", proven by the platform, not claimed by the agent.
* **The same idea as the model key.** The [sandbox section]({{< relref "agent-security/sandbox" >}}) keeps the model key out of the sandbox with a placeholder. The [attested identity chapter]({{< relref "agent-security/agent-identity/attested-identity" >}}) does the same for *identity*: the MCP Gateway token is a second provider credential, minted from the sandbox's SVID and placed by the supervisor at egress.

## Glossary in thirty seconds

* **Trust domain**: the boundary of one SPIRE Server's authority.
* **SVID**: the identity document (certificate or JWT).
* **Workload API**: the local socket where workloads get their SVIDs. No authentication needed; the agent attests the caller.
* **Selectors**: attributes used to match a workload (`k8s:ns:foo`, `k8s:sa:bar`).
* **Registration entry**: SPIFFE ID plus selectors plus parent (which agent may issue it).
* **Trust bundle**: CA certificates (X.509) and public keys (JWT) to verify SVIDs from a trust domain.
* **Federation**: exchanging bundles so two trust domains can verify each other.
