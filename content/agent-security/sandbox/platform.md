---
title: "Platform"
description: "Turn the operators into running services: the DataScienceCluster, Kuadrant, MLflow, and the cluster-wide network rule that makes the gateway the only door to the tools."
weight: 12
---

Turn the operators into running services: the DataScienceCluster, Kuadrant, MLflow, and the cluster-wide network rule that makes the gateway the only door to the tools.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

An operator installed is a promise, not a service. This page makes the promises real with one object each: a `DataScienceCluster` that switches on the RHOAI components this manual uses, a `Kuadrant` that starts the policy engine, and an `MLflow` that starts the trace store. None of them is tenant-specific, so there are no templates here.

Then one rule that *is* about security. The operator that runs MCP servers puts a NetworkPolicy on each of them that allows traffic from anywhere, and NetworkPolicies only ever add permission, so nothing in a namespace can take that allowance back. An **AdminNetworkPolicy** is evaluated before every NetworkPolicy and can say no. The one here says: an MCP server may be reached by the gateway's proxy and by the gateway's broker, and by nobody else. Without it, the gateway and every policy you later put on it could be walked around.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| DataScienceCluster | API `v2`, RHOAI 3.5 | `v2` is the storage version in 3.5 and its component list differs from `v1`. |
| Kuadrant | 1.4.3 | One per cluster; Authorino and Limitador instances land in `kuadrant-system`. |
| MLflow | RHOAI 3.5 MLflow operator | Cluster-scoped, must be named `mlflow`, deployed into `redhat-ods-applications`. |
| AdminNetworkPolicy | `policy.networking.k8s.io/v1alpha1` | OVN-Kubernetes; priority 55, selects namespaces labelled `agent-security/tenant=true`. |
| Validation status | not executed on the shared test cluster (cluster singletons already existed): manifests compared with the live objects; from-zero run pending (`docs/backlog.md`) | The AdminNetworkPolicy *was* applied and its effect verified in [Tools Through One Door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}). |

## Prerequisites

* [Operators]({{< relref "agent-security/sandbox/operators" >}}) completed: all CSVs `Succeeded`.

## Installation

Apply the four sub-directories one at a time: each CRD exists only once its operator is up, so a single apply of the whole directory fails on a fresh cluster.

### Step 1: The DataScienceCluster

```sh
oc apply -k manifests/a2-platform/rhoai
```

It switches on `kserve`, `aigateway`, `mcplifecycleoperator`, `mlflowoperator` and `dashboard`, and sets every other component to `Removed`. Wait for it:

```sh
oc wait datasciencecluster/default-dsc --for=condition=Ready --timeout=20m
oc get datasciencecluster default-dsc -o jsonpath='{range .status.conditions[?(@.status=="True")]}{.type}{"\n"}{end}' | grep -i ready
```

Expected output (seen on the test cluster):

```text
Ready
ComponentsReady
ModulesReady
AIGatewayReady
DashboardReady
KserveReady
MCPLifecycleOperatorReady
MLflowOperatorReady
```

`AIGatewayReady` is what creates the `data-science-gateway-class` GatewayClass; `MCPLifecycleOperatorReady` provides the `MCPServer` CRD.

### Step 2: Kuadrant

```sh
oc apply -k manifests/a2-platform/kuadrant
scripts/kuadrant-restart-if-stuck.sh
```

The script waits until Kuadrant reports `Ready`, and restarts the operator pod if it has fallen into the start-up race of Issue 1. Expected output ends with:

```text
[..] Kuadrant Ready (restarts: 0)
```

### Step 3: MLflow

```sh
oc apply -k manifests/a2-platform/mlflow
oc wait mlflow/mlflow --for=condition=Available --timeout=10m
```

### Step 4: The one door rule

Before applying, check that priority 55 is free; two AdminNetworkPolicies at one priority are undefined behaviour:

```sh
oc get adminnetworkpolicy -o custom-columns=NAME:.metadata.name,PRIO:.spec.priority
oc apply -k manifests/a2-platform/network
```

Expected output:

```text
adminnetworkpolicy.policy.networking.k8s.io/agent-security-mcp-servers-gateway-only created
```

It selects pods labelled `app: mcp-server` in namespaces labelled `agent-security/tenant: "true"`; the [OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) chapter puts that label on your namespace. Allowed sources are the Gateway's Envoy pods and the MCP Gateway broker; a final `Deny` covers every namespace, including the tenant's own.

## Verification

```sh
oc get kuadrant kuadrant -n kuadrant-system -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}{"\n"}'
oc get mlflow mlflow -o jsonpath='{range .status.conditions[*]}{.type}={.status} {end}{"\n"}'
oc get gatewayclass
```

Expected output (seen on the test cluster):

```text
Kuadrant is ready
MLflowOperatorReady=True Available=True Progressing=False Migration=True
NAME                         CONTROLLER                           ACCEPTED   AGE
data-science-gateway-class   openshift.io/gateway-controller/v1   True       2d
```

The effect of the AdminNetworkPolicy is shown in [Tools Through One Door]({{< relref "agent-security/sandbox/tools-through-the-gateway#step-5-close-the-side-door" >}}), once there is an MCP server to protect.

## Issue 1: The Kuadrant operator checks for its dependencies once, at start-up {#issue-1}

**Issue:** not yet filed; reproduced on the workshop clusters this manual grew out of and documented in this guide (`docs/upstream-issues/kuadrant-operator-dependency-resolution-once.md`).
**Status:** worked around by `scripts/kuadrant-restart-if-stuck.sh`.

### Symptoms

Every AuthPolicy in every namespace is rejected, for the life of the operator pod:

```text
Accepted=False  reason=MissingDependency
"[Authorino Operator] is not installed, please restart Kuadrant Operator pod once dependency has been installed"
```

A sibling failure reports `LimitadorNotReady` instead, with no Authorino or Limitador instance ever created and `cannot find RESTMapping for ... Kind Kuadrant` in the operator log.

### Diagnosis

```sh
oc get kuadrant kuadrant -n kuadrant-system -o jsonpath='{.status.conditions[?(@.type=="Ready")]}{"\n"}'
oc get authorinos.operator.authorino.kuadrant.io,limitadors.limitador.kuadrant.io -n kuadrant-system
```

OLM installs RHCL, Authorino and Limitador from one InstallPlan, so the operator pods start within seconds of each other, and Kuadrant sometimes looks before Authorino is up. It caches the answer.

### Workaround

Delete the Kuadrant operator pod once Authorino's operator is `Available`; it re-resolves on start. `oc rollout restart` does not work: the Deployment is owned by the CSV and OLM reverts the annotation within seconds. The script does exactly this, and only when the dependency is actually up.

> [!NOTE]
> The cost is a one-off restart of the operator during installation. Nothing running is affected.

## Issue 2: The MCP lifecycle operator's NetworkPolicy allows ingress from anywhere {#issue-2}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/mcp-lifecycle-operator-open-networkpolicy.md`).
**Status:** worked around by the AdminNetworkPolicy in `manifests/a2-platform/network`.

### Symptoms

A pod with no token reaches an MCP server directly on port 8080 with HTTP 200, around every gateway policy. Deleting the operator's NetworkPolicy does not help; it is recreated.

### Diagnosis

```sh
oc get networkpolicy -n <ns> -o yaml | grep -B2 -A8 "mcp-server"
```

The generated policy has an `ingress` rule with ports but no `from` selector. NetworkPolicies are additive, so no other NetworkPolicy can narrow it.

### Workaround

An AdminNetworkPolicy, evaluated before NetworkPolicies, whose `Deny` wins. The chapter after next shows the direct call answering 200 before it is applied and timing out after.

> [!NOTE]
> The cost is a cluster-scoped object, which needs `cluster-admin`, and one more label on every tenant namespace.

## Next step

[The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) installs OpenShell and stores the model key where the agent cannot read it.
