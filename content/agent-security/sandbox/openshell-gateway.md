---
title: "The OpenShell Gateway"
description: "Install the OpenShell gateway 0.0.116 on OpenShift, run its CLI, and store the model key where the agent can never read it."
weight: 13
---

Install the OpenShell gateway 0.0.116 on OpenShift, run its CLI, and store the model key where the agent can never read it.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

OpenShell has two halves. The **gateway** is the control plane: it creates sandboxes, keeps the real credentials, and holds the policy. The **supervisor** runs inside every sandbox as the first process and enforces that policy from the inside. This page installs the gateway and teaches it the one secret this section needs, the model's API key, as a **provider**.

A provider is a credential with a *profile*: the profile says which host the credential may be sent to and in which header. The sandbox never receives the credential. It receives an opaque placeholder in the environment variable the agent expects, and when a request leaves the box for the profile's host, the supervisor's proxy swaps the placeholder for the real value on the wire. An agent tricked into printing its environment leaks a string that works only from inside that one box.

![A credential the agent can use but never read](images/openshell-model.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShell gateway chart | 0.0.116, vendored at `charts/vendor/helm-chart-0.0.116.tgz` | OCI manifest digest in `charts/vendor/DIGEST`. Re-vendor with `helm pull oci://ghcr.io/nvidia/openshell/helm-chart --version <v>`. |
| OpenShell CLI | 0.0.116 | Must equal the chart version; they speak a versioned protocol and a mismatch shows up as an odd failure, not a version complaint. |
| CLI image (Pod variant) | `quay.io/rlundber/openshell-cli:test1` | The CLI plus an ssh client (`sandbox create` and `upload` need one). Source in `examples/hermes/image/Containerfile.cli`. |
| OpenShift | 4.22 | Sandbox pods need the `privileged` SCC; the gateway runs under `restricted-v2`. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec`; `Credential keys:` re-confirmed on a from-zero provider 2026-12-04 (ngzqj) | Every expected output below was seen. The credential is stored under `OPENAI_API_KEY`, the profile's `env_vars` entry: on OpenShell 0.0.116 that is the name the sandbox's env var takes, and storing it as `api_key` instead injects nothing (see the comment in `scripts/seed-model-provider.sh`). |

## Prerequisites

* [Platform]({{< relref "agent-security/sandbox/platform" >}}) completed (the `Sandbox` CRD and the AdminNetworkPolicy exist).
* `source scripts/env.sh`, and `MODEL_BASE_URL`, `MODEL_NAME`, `MODEL_API_KEY` exported ([Before You Start]({{< relref "agent-security/before-you-start#step-3-bring-the-model" >}})).

## Installation

### Step 1: The namespace and the SCC binding

```sh
scripts/render.sh manifests/a3-openshell/namespace.yaml.tmpl | oc apply -f -
scripts/render.sh manifests/a3-openshell/scc-rolebinding.yaml.tmpl | oc apply -f -
```

Expected output:

```text
namespace/agentsec-agentops created
rolebinding.rbac.authorization.k8s.io/agentsec-openshell-sandbox-privileged-scc created
```

The namespace carries the label `agent-security/tenant: "true"` that puts it in scope of the AdminNetworkPolicy. The RoleBinding grants the `privileged` SCC to one ServiceAccount, `<release>-sandbox`, which the chart creates in the next step: sandbox pods run as root with `SYS_ADMIN`, `NET_ADMIN` and `SYS_PTRACE` so the supervisor can set up Landlock and the sandbox's own network namespace.

### Step 2: Install the gateway with Helm

```sh
helm upgrade --install "$OPENSHELL_RELEASE" charts/vendor/helm-chart-0.0.116.tgz \
  -n "$NS" -f manifests/a3-openshell/values-openshell.yaml --wait --timeout 10m
```

Expected output:

```text
Release "agentsec-openshell" does not exist. Installing it now.
NAME: agentsec-openshell
NAMESPACE: agentsec-agentops
STATUS: deployed
REVISION: 1
```

The release name must contain `openshell`: the chart derives the sandbox ServiceAccount (`<release>-sandbox`) from it, and both names become identities in the [Attested Identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) chapter. The values file changes four things from the chart defaults, each with a comment saying why: the Agent Sandbox preflight is off (Issue 1), the fixed UID and fsGroup are removed for OpenShift's SCCs, `server.auth.allowUnauthenticatedUsers` is on because the CLI is already authenticated by mTLS, and SPIFFE token grants are off until the identity section.

### Step 3: Network policies and a place to run the CLI

```sh
scripts/render.sh manifests/a3-openshell/networkpolicies.yaml.tmpl | oc apply -f -
scripts/render.sh manifests/a3-openshell/cli-pod.yaml.tmpl | oc apply -f -
oc rollout status deploy/openshell-cli -n "$NS" --timeout=300s
```

Expected output:

```text
networkpolicy.networking.k8s.io/openshell-gateway-ingress created
networkpolicy.networking.k8s.io/openshell-sandbox-ingress created
deployment.apps/openshell-cli created
deployment "openshell-cli" successfully rolled out
```

The gateway now accepts connections only from the CLI pod and from sandbox pods; a sandbox accepts only the gateway's exec tunnel on port 2222. The CLI pod mounts the client certificate the chart generated (Secret `openshell-client-tls`) and registers the gateway under the name `openshell` when it starts.

### Step 4: Choose where you type `openshell`

Every `openshell` command in this manual runs the same way in both variants. Pick one with the selector at the top of the page.

{{< variant cli "pod" >}}
The CLI runs in the pod from Step 3, where the client certificate already is. Source one file and a shell function named `openshell` forwards every command there, copying `--file` arguments and the directory of `sandbox upload` into the pod first:

```sh
source scripts/openshell-via-pod.sh
```

Expected output:

```text
openshell -> CLI pod in agentsec-agentops
```

This is the variant the manual was validated with.
{{< /variant >}}

{{< variant cli "workstation" >}}
The CLI runs on your machine, which must have `openshell` 0.0.116 installed and a port-forward to the gateway open in another terminal:

```sh
oc port-forward -n "$NS" svc/"$OPENSHELL_RELEASE" 8080:8080
```

Then copy the client certificate out of the cluster into the CLI's configuration directory and register the gateway:

```sh
scripts/openshell-client-bundle.sh
```

> [!WARNING]
> **Untested on this manual's gateway version.** `sandbox create` and `sandbox upload` open an ssh tunnel through the gateway, and the port-forward path was not exercised on 0.0.116. If it fails, use the Pod variant.
{{< /variant >}}

### Step 5: Check the CLI sees the gateway

```sh
openshell gateway list
openshell sandbox list
```

Expected output:

```text
  NAME       ENDPOINT                                                             TYPE   SOURCE  AUTH
* openshell  https://agentsec-openshell.agentsec-agentops.svc.cluster.local:8080  local  user    mtls
No sandboxes found.
```

### Step 6: Store the model key in the gateway

```sh
scripts/seed-model-provider.sh
```

The script renders `profiles/model-endpoint-profile.yaml.tmpl` with your model's host, imports it, and creates provider `model` with the key from `MODEL_API_KEY`. The key goes from your shell into the gateway's encrypted store and nowhere else. Expected output:

```text
Provider profile lint passed.
Imported 1 provider profile.
profile model-endpoint imported (host <your-model-host>)
✓ Created provider model
provider model created
NAME   TYPE            CREDENTIAL_KEYS   CONFIG_KEYS
model  model-endpoint  1                 0
```

## Verification

```sh
oc get pods,svc,secret -n "$NS" -o name | grep -v dockercfg | sort
openshell provider get model
```

Expected output:

```text
pod/agentsec-openshell-0
pod/openshell-cli-7f77d5c64-ch5s5
secret/agentsec-openshell-credential-storage-key-encryption-key
secret/agentsec-openshell-jwt-keys
secret/openshell-client-tls
secret/openshell-server-tls
secret/sh.helm.release.v1.agentsec-openshell.v1
service/agentsec-openshell
Provider:

  Id: 1e49700f-ba85-4aa4-8c2a-a8fbb0dd31e5
  Name: model
  Type: model-endpoint
  Resource version: 1
  Credential keys: OPENAI_API_KEY
  Config keys: <none>
```

The gateway is a StatefulSet of one pod; the two TLS Secrets are its server certificate and the client certificate the CLI uses; `credential-storage-key-encryption-key` is what encrypts the provider store. Nothing lists the key's value, and no command does.

## Issue 1: The chart's Agent Sandbox preflight fails every client-side render {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/openshell-agent-sandbox-preflight-client-render.md`).
**Status:** worked around in `manifests/a3-openshell/values-openshell.yaml` (`agentSandbox.preflight.enabled: false`).

### Symptoms

`helm template`, and GitOps tools that render client-side, fail with:

```text
Agent Sandbox is required but neither agents.x-k8s.io/v1beta1 nor v1alpha1 is served by this cluster
```

although the CRDs are installed.

### Diagnosis

The preflight (new in 0.0.116) checks `.Capabilities.APIVersions` at render time. A client-side render has no cluster to ask, so the check always fails.

### Workaround

Disable the preflight. Nothing is lost: if Agent Sandbox really were missing, `openshell sandbox create` fails with a clearer message.

> [!NOTE]
> The cost is one less early warning on a cluster where the operator was forgotten.

## Issue 2: A legacy `--type openai` provider delivers no credential to the sandbox {#issue-2}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/openshell-legacy-provider-no-credential.md`).
**Status:** worked around by `profiles/model-endpoint-profile.yaml.tmpl` and `scripts/seed-model-provider.sh`.

### Symptoms

A provider created with `openshell provider create --type openai` attaches to a sandbox without error, but `OPENAI_API_KEY` is absent inside the sandbox and the agent sends whatever literal its configuration holds (`${OPENAI_API_KEY}`), which the model endpoint rejects.

### Diagnosis

```sh
openshell provider get model | grep Type
openshell sandbox exec --name <sandbox> -- sh -c 'echo "${OPENAI_API_KEY:-<empty>}"'
```

A legacy-type provider has no profile endpoints, so OpenShell has nothing to bind the credential to and injects nothing. `provider update` cannot change a type.

### Workaround

Create the provider from a profile that names your model's host (the one in the repository does). A provider that already exists with the wrong type must be deleted and recreated; the seed script does this, and refuses while a sandbox still has it attached.

> [!NOTE]
> The cost is a profile file per kind of endpoint. The profile also binds the key to that host and nothing else, which is a gain.

## Next step

[Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) creates the box, starts the agent in it and opens the first door.
