---
title: "Operators"
description: "Install the operators the sandbox section needs: Agent Sandbox, Red Hat OpenShift AI, Red Hat Connectivity Link and the MCP Gateway, pinned to tested versions."
weight: 11
---

Install the operators the sandbox section needs: Agent Sandbox, Red Hat OpenShift AI, Red Hat Connectivity Link and the MCP Gateway, pinned to tested versions.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Operators are the cluster's package manager for anything bigger than a container: each one installs a piece of software and keeps it running from a few Kubernetes objects. Four are needed before anything in this section can run. **Agent Sandbox** gives OpenShell a `Sandbox` object to create pods through. **Red Hat OpenShift AI** brings the Gateway API class the MCP Gateway rides on, the operator that runs MCP servers, and MLflow. **Red Hat Connectivity Link** brings the policy engine that will later check tokens at the gateway. The **MCP Gateway** operator brings the gateway itself. (The acronyms are unpacked in the [glossary]({{< relref "agent-security/before-you-start#glossary" >}}).)

Every one is pinned to the version this manual was tested with, and nothing upgrades on its own: each Subscription uses manual approval, and a small script approves only the InstallPlans whose contents are on a list you can read.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Agent Sandbox operator | 0.9.0 (channel `preview-0.9`) | Tech Preview. Provides the `Sandbox` CRD. |
| Red Hat OpenShift AI | 3.5.0 (channel `stable-3.5`) | Only `aigateway`, `mcplifecycleoperator`, `mlflowoperator`, `kserve` and `dashboard` are switched on, in the next chapter. |
| Red Hat Connectivity Link | 1.4.3 (channel `stable`) | Pulls in Authorino 1.4.3, Limitador 1.4.2 and the DNS operator 1.4.2 through OLM. |
| MCP Gateway operator | 0.7.1 (channel `preview`) | Tech Preview. Must share a namespace with RHCL (Issue 1). |
| Catalog | `redhat-operators` on OpenShift 4.22 | A catalog refresh can retire a pinned CSV; the symptom is a Subscription with no InstallPlan. |
| Validation status | not executed on the shared test cluster (cluster singletons already existed): manifests compared with the live objects; from-zero run pending (`docs/backlog.md`) | Every Subscription field below matched the live cluster. |

## Prerequisites

* [Before You Start]({{< relref "agent-security/before-you-start" >}}) completed: `oc` logged in as `cluster-admin`, `source scripts/env.sh` done.

## Installation

### Step 1: Look at what will be installed

Three directories, one per namespace. Each holds a Namespace, an OperatorGroup and one or two Subscriptions:

```sh
ls manifests/a1-operators/*/ && cat manifests/a1-operators/pins.txt
```

Expected output:

```text
manifests/a1-operators/agent-sandbox/:
kustomization.yaml  namespace.yaml  operatorgroup.yaml  subscription-agent-sandbox-operator.yaml

manifests/a1-operators/rhcl-mcp-gateway/:
kustomization.yaml  namespace.yaml  operatorgroup.yaml  subscription-mcp-gateway.yaml  subscription-rhcl-operator.yaml

manifests/a1-operators/rhoai/:
kustomization.yaml  namespace.yaml  operatorgroup.yaml  subscription-rhods-operator.yaml
# Every CSV an InstallPlan may contain before scripts/approve-installplans.sh approves it.
...
agent-sandbox-operator.v0.9.0
rhods-operator.3.5.0
rhcl-operator.v1.4.3
authorino-operator.v1.4.3
limitador-operator.v1.4.2
dns-operator.v1.4.2
mcp-gateway.v0.7.1
```

`pins.txt` is the allow-list: an InstallPlan is approved only if every CSV in it appears there. RHCL's plan carries five CSVs, which is why its dependencies are listed too.

### Step 2: Create the Subscriptions

```sh
oc apply -k manifests/a1-operators
```

Expected output:

```text
namespace/agent-sandbox-system created
namespace/kuadrant-system created
namespace/redhat-ods-operator created
operatorgroup.operators.coreos.com/agent-sandbox-system-og created
operatorgroup.operators.coreos.com/kuadrant-system-og created
operatorgroup.operators.coreos.com/redhat-ods-operator-og created
subscription.operators.coreos.com/agent-sandbox-operator created
subscription.operators.coreos.com/mcp-gateway created
subscription.operators.coreos.com/rhcl-operator created
subscription.operators.coreos.com/rhods-operator created
```

### Step 3: Approve the InstallPlans

```sh
scripts/approve-installplans.sh manifests/a1-operators/pins.txt
```

The script waits for each pinned CSV's InstallPlan to appear, refuses any plan that carries a CSV not on the list (and names it), and approves the rest. Expected output ends with:

```text
all pinned InstallPlans approved
```

## Verification

```sh
oc get sub -A -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name,CHANNEL:.spec.channel,CSV:.status.installedCSV,APPROVAL:.spec.installPlanApproval | grep -E "agent-sandbox|rhods|rhcl|mcp-gateway"
```

Expected output (seen on the test cluster):

```text
agent-sandbox-system   agent-sandbox-operator   preview-0.9   agent-sandbox-operator.v0.9.0   Manual
kuadrant-system        mcp-gateway              preview       mcp-gateway.v0.7.1              Manual
kuadrant-system        rhcl-operator            stable        rhcl-operator.v1.4.3            Manual
redhat-ods-operator    rhods-operator           stable-3.5    rhods-operator.3.5.0            Manual
```

Then the CSVs themselves, all `Succeeded`:

```sh
oc get csv -n kuadrant-system -o custom-columns=CSV:.metadata.name,PHASE:.status.phase
```

Expected output:

```text
agent-sandbox-operator.v0.9.0                 Succeeded
authorino-operator.v1.4.3                     Succeeded
dns-operator.v1.4.2                           Succeeded
limitador-operator.v1.4.2                     Succeeded
mcp-gateway.v0.7.1                            Succeeded
rhcl-operator.v1.4.3                          Succeeded
rhods-operator.3.5.0                          Succeeded
```

Every operator here installs in `AllNamespaces` mode, so each CSV is copied into every namespace; listing one namespace shows them all. A CSV that stays in `Pending` or `Failed` for more than a few minutes: `oc describe csv <name> -n <ns>` says why, usually an InstallPlan that was never approved.

## Issue 1: The MCP Gateway operator resolves its RHCL dependency into its own namespace {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/mcp-gateway-olm-dependency-namespace.md`).
**Status:** worked around by the layout of `manifests/a1-operators`.

### Symptoms

The MCP Gateway operator installed in its own namespace produces a second copy of the RHCL operator there, and one of the two Authorino operators reports `InterOperatorGroupOwnerConflict`.

### Diagnosis

```sh
oc get csv -A | grep -E "rhcl-operator|authorino" | sort -u
```

Two different namespaces each *owning* (not merely listing a copy of) `rhcl-operator` and `authorino-operator`, and a CSV in phase `Failed` with the conflict reason.

### Workaround

The `mcp-gateway` bundle declares a dependency on the `rhcl-operator` package, and OLM satisfies a package dependency inside the dependent operator's own namespace. Put both Subscriptions in `kuadrant-system`, as `manifests/a1-operators/rhcl-mcp-gateway/` does.

> [!NOTE]
> The cost is that the MCP Gateway operator cannot be installed or removed independently of RHCL.

## Next step

[Platform]({{< relref "agent-security/sandbox/platform" >}}) turns the operators into running services and adds the one network rule that makes the gateway the only door to the tools.
