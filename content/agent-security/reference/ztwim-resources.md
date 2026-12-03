---
title: "ZTWIM Resources"
description: "What Zero Trust Workload Identity Manager runs for each of the five cluster CRs, the three values that must line up, how a pod is registered and consumes its SVID, and the OIDC bridge to everything that is not SPIFFE."
weight: 82
---

What Zero Trust Workload Identity Manager runs for each of the five `cluster` CRs, the three values that must line up, how a pod is registered and consumes its SVID, and the OIDC bridge to everything that is not SPIFFE.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

You do not install SPIRE with Helm on OpenShift. You install a Red Hat operator and write a handful of custom resources, all named `cluster`, and the operator deploys and reconciles everything in the `zero-trust-workload-identity-manager` namespace. This page says what each resource makes the operator run, and which of their fields have to agree with each other. The [SPIRE chapter]({{< relref "agent-security/agent-identity/spire" >}}) applies them in order.

![ZTWIM resources and what they run](images/ztwim-resources.svg)

## Version Notes

| Component | Described here |
| --- | --- |
| Zero Trust Workload Identity Manager | 1.1.3, package `openshift-zero-trust-workload-identity-manager`, channel `stable-v1` |
| OpenShift | 4.22 (the 4.19 documentation covers releases 0.1.0 to 1.0.4; the CR shapes are the same) |

## The CRs and what each one does

Create them in this order:

| # | CR (`name: cluster`) | Deploys | What it is for |
| --- | --- | --- | --- |
| 1 | `ZeroTrustWorkloadIdentityManager` | nothing by itself | Sets `trustDomain` (immutable), `clusterName`, `bundleConfigMap` (default `spire-bundle`). The documentation's examples use the apps domain; this manual deliberately uses the fixed `agentops.lab`, because a trust domain that changed with the cluster would invalidate every Keycloak client id and every policy predicate built on it |
| 2 | `SpireServer` | StatefulSet `spire-server` (two containers: the server and the **SPIRE Controller Manager**) plus a PVC | The CA; signs SVIDs; stores registration entries. Sets `jwtIssuer`, `caValidity: 24h0m0s`, `defaultX509Validity: 1h0m0s`, `defaultJWTValidity: 5m0s`, `caKeyType` |
| 3 | `SpireAgent` | DaemonSet `spire-agent` | One per node. `nodeAttestor.k8sPSATEnabled`, `workloadAttestors.k8sEnabled`, socket directory `/run/spire/agent-sockets` |
| 4 | `SpiffeCSIDriver` | DaemonSet `spire-spiffe-csi-driver` | Mounts the agent socket into pods through an inline `csi.spiffe.io` volume. `agentSocketPath` must equal the agent's socket path |
| 5 | `SpireOIDCDiscoveryProvider` | Deployment `spire-spiffe-oidc-discovery-provider` plus a Route | Publishes `/.well-known/openid-configuration` and the **JWKS**, so systems that are not SPIFFE-aware (Keycloak, Vault, Azure Entra, Authorino) can verify JWT-SVIDs. `jwtIssuer` must equal the server's |
| + | `ClusterSPIFFEID` | registration entries | "Which pods get which SPIFFE ID". Read by the Controller Manager. The operator creates a default one that covers every namespace except its own |
| + | `ClusterFederatedTrustDomain` | bundle sync | Trust another trust domain (another cluster, another SPIRE). Not used here |

### The SPIRE Controller Manager

It runs *inside* the `spire-server` pod and talks to the server over a private Unix socket. It watches pods and `ClusterSPIFFEID` CRs and creates, updates and deletes SPIRE registration entries. You never run `spire-server entry create` by hand: you write YAML, or rely on the default.

## The three values that must line up

| This | must equal | or |
| --- | --- | --- |
| `SpireAgent.socketPath` | `SpiffeCSIDriver.agentSocketPath` | pods mount an empty directory and every fetch fails |
| `SpiffeCSIDriver.pluginName` | `SpireOIDCDiscoveryProvider.csiDriverName` and the `driver:` in every pod's volume | the discovery provider itself gets no SVID |
| `SpireServer.jwtIssuer` | `SpireOIDCDiscoveryProvider.jwtIssuer`, which must also be the Route's real hostname | discovery serves an issuer that does not match the `iss` in the token, and every verification fails with something that reads like a key problem |

> [!WARNING]
> The operator uses the `jwtIssuer` host **verbatim** as the Route host, and DNS labels cap at 63 characters. The derived name `spire-spiffe-oidc-discovery-provider-<namespace>.<domain>` is a 73-character label and the Route is silently rejected (`ManagedRouteCreationFailed`, `spec.host: Invalid value`) while every other status stays green. This manual uses `spire-oidc.<domain>` for that reason. See the [SPIRE chapter's issue]({{< relref "agent-security/agent-identity/spire" >}}).

## The manual's CRs

The five files in `manifests/c1-spire/instance/` are the shapes above with this manual's values filled in by `scripts/render.sh`. The one worth reading twice:

```yaml
apiVersion: operator.openshift.io/v1alpha1
kind: SpireServer
metadata:
  name: cluster
spec:
  jwtIssuer: "https://spire-oidc.<apps domain>"
  caKeyType: rsa-2048
  caValidity: 24h0m0s
  defaultX509Validity: 1h0m0s
  defaultJWTValidity: 5m0s
  datastore:
    databaseType: sqlite3
    connectionString: "/run/spire/data/datastore.sqlite3"
  persistence:
    accessMode: ReadWriteOnce
    size: 2Gi
```

Durations are spelled the way the operator normalises them (`1h0m0s`, not `1h`), so a GitOps tool does not report the CR out of sync forever over a formatting difference.

## Registering a workload: `ClusterSPIFFEID`

The operator installs the upstream SPIRE Controller Manager CRD and creates a default entry:

```yaml
apiVersion: spire.spiffe.io/v1alpha1
kind: ClusterSPIFFEID
metadata:
  name: zero-trust-workload-identity-manager-spire-default
spec:
  className: zero-trust-workload-identity-manager-spire
  fallback: true
  spiffeIDTemplate: "spiffe://{{ .TrustDomain }}/ns/{{ .PodMeta.Namespace }}/sa/{{ .PodSpec.ServiceAccountName }}"
  namespaceSelector:
    matchExpressions:
      - key: kubernetes.io/metadata.name
        operator: NotIn
        values: [zero-trust-workload-identity-manager]
```

Every pod in every other namespace gets the ID of *its own* namespace and ServiceAccount. A different pod in the same namespace gets a different ID; it cannot claim the sandbox's. This is why the manual needs no `ClusterSPIFFEID` of its own: the OpenShell gateway (ServiceAccount `<release>`) and its sandboxes (ServiceAccount `<release>-sandbox`) each get their own ID for free, and why there are two Keycloak clients in [Keycloak's trust]({{< relref "agent-security/reference/keycloak-trust" >}}).

## Consuming it from a pod

```yaml
spec:
  containers:
    - name: app
      volumeMounts:
        - { name: spiffe-workload-api, mountPath: /spiffe-workload-api, readOnly: true }
  volumes:
    - name: spiffe-workload-api
      csi:
        driver: csi.spiffe.io
        readOnly: true
```

Then, from the pod, with the CLI: `spire-agent api fetch jwt -socketPath /spiffe-workload-api/spire-agent.sock -audience <aud>`. The manual's test pod (`manifests/c1-spire/test/svid-test-pod.yaml.tmpl`) does exactly this. OpenShell does it for you: one Helm value mounts the same volume into the gateway and every sandbox ([attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}})).

## The OIDC bridge to the non-SPIFFE world

The OpenShift documentation shows the same pattern twice, and it is exactly the pattern Keycloak follows:

* **Vault**: enable the JWT auth method with `oidc_discovery_url=https://spire-oidc.<apps domain>`, bind a role to `sub: spiffe://<td>/ns/demo/sa/client`, and the pod logs in with a JWT-SVID fetched for that audience.
* **Azure Entra ID**: the workload fetches a JWT-SVID with audience `api://AzureADTokenExchange` and Azure trusts the SPIRE issuer as a federated credential. No Azure secret in the cluster.

*Pattern:* SPIRE issues; the OIDC Discovery Provider publishes the keys; the relying party trusts the issuer; the JWT-SVID is exchanged for a local token. Keycloak is one more relying party.

## Federation, briefly

Each SPIRE exposes a *bundle endpoint*. You bootstrap trust once, create a `ClusterFederatedTrustDomain` per remote domain, and the Controller Manager keeps bundles in sync. Federation cannot be turned off once enabled. It is only relevant when two clusters run separate SPIREs; this manual runs one.
