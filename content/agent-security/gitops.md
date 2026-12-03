---
title: "Appendix: The GitOps Way"
description: "The same manifests applied by Argo CD: sync waves, the dry-run trap, the approver and post-sync Jobs, and the fields operators write back."
weight: 60
---

The same manifests applied by Argo CD: sync waves, the dry-run trap, the approver and post-sync Jobs, and the fields operators write back.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Everything in this manual is applied by hand so that each step can be verified before the next. GitOps is the opposite promise: put the manifests in a repository, point a controller (Argo CD, here as OpenShift GitOps) at it, and the cluster converges to what the repository says, again and again. The manifests under `manifests/` work for both. What does not carry over as-is is *order*: a hand-run chapter waits for an operator before applying its custom resources, and a controller has to be told to. This appendix is about the four places where "just sync it" needs help, and it shows what the manual's own test cluster did about each. The whole workshop this manual was distilled from runs that way; the pieces below are lifted from it.

![Sync waves and the two Jobs](images/gitops-waves.svg)

> [!NOTE]
> **Status.** The patterns below run every day on the workshop's clusters, in the charts this manual was distilled from. The `gitops/` directory in this repository re-expresses them against `manifests/`; those files have been rendered and dry-run, not synced by an Argo CD instance yet.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShift GitOps (Argo CD) | 1.20 | The workshop's version. Any recent Argo CD has sync waves, hooks and `SkipDryRunOnMissingResource`. |
| Validation status | **not executed from this repository**; the patterns are in production use in the source workshop | See the note above. |

## Prerequisites

* OpenShift GitOps installed, with an `AppProject` allowed to deploy into the namespaces the manual uses (the tenant namespace, `keycloak`, and the operator namespaces for cluster-scoped Applications).
* A fork of this repository that Argo CD can read, if you change anything; the Applications in `gitops/apps/` point at the upstream repository and the `main` branch.

## The four things that do not just sync

### 1. CRDs that arrive in the same sync as the objects that use them

Argo CD dry-runs every object before a sync. A `SpireServer` or a `DataScienceCluster` whose CRD is installed by an operator in the *same* Application fails that dry run ("unknown kind"), and the whole sync is refused, including the Subscription that would have installed the CRD. Two things fix it together: sync waves, so the Subscription lands first; and the annotation that tells Argo CD to skip the dry run for an object whose kind is not there yet:

```yaml
metadata:
  annotations:
    argocd.argoproj.io/sync-wave: "1"
    argocd.argoproj.io/sync-options: SkipDryRunOnMissingResource=true
```

Where it bites in this manual: every CR in `manifests/a2-platform/`, `manifests/c1-spire/instance/`, the `Keycloak` and `KeycloakRealmImport` objects, and every `AuthPolicy`, `MCPGatewayExtension` and `MCPServerRegistration`.

### 2. Manual InstallPlan approval needs an approver

Every Subscription in `manifests/` pins a `startingCSV` and sets `installPlanApproval: Manual`, so a catalog refresh cannot move you off tested versions. By hand, `scripts/approve-installplans.sh` approves the initial plan. Under GitOps nothing would, and a fresh cluster stops with every Subscription `UpgradePending`. The fix is a Job that does what the script does: approve an InstallPlan only when every CSV in it is pinned, as a Sync hook in the *same* wave as the Subscriptions (an earlier wave has nothing to approve yet; a later wave waits on the very thing it would unblock).

`gitops/approve-installplans-job.yaml` is that Job: it mounts the pins files and runs the same logic as the script.

```yaml
metadata:
  annotations:
    argocd.argoproj.io/hook: Sync
    argocd.argoproj.io/hook-delete-policy: BeforeHookCreation   # a Job's spec is immutable; re-create it on every sync
    argocd.argoproj.io/sync-wave: "-2"                           # the Subscriptions' wave
```

One more detail from the field: an InstallPlan is not one CSV. RHCL's carries five (rhcl, authorino, limitador, dns, mcp-gateway). Match the pinned CSV anywhere in the plan's list, and refuse the plan if it carries anything that is not pinned.

### 3. Steps that are not objects: the realm delta and the gateway rollout

Two of the manual's steps are actions, not desired state. The [realm identity delta]({{< relref "agent-security/agent-identity/attested-identity" >}}) is applied through Keycloak's admin API because a `KeycloakRealmImport` applies once and never again. The [gateway rollout]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) restarts Envoy because Kuadrant's policy module does not load reliably into a running one. Under GitOps both become PostSync hook Jobs: they run after the objects of the sync are healthy, and `BeforeHookCreation` lets them run again next time.

```yaml
metadata:
  annotations:
    argocd.argoproj.io/hook: PostSync
    argocd.argoproj.io/hook-delete-policy: BeforeHookCreation
```

The Jobs need credentials the chapters pass from your shell: the realm admin password for the delta, nothing for the rollout. Under GitOps they come from Secrets you create outside the repository, mounted into the Job.

### 4. Fields the operator writes back

Some operators normalise what you wrote and write it back into the CR. A controller then sees a difference between the repository and the cluster forever (OutOfSync, and with self-heal on, a fight). Two seen in this manual:

| Object | You write | The operator stores | What to do |
| --- | --- | --- | --- |
| `SpireServer` durations | `1h`, `5m`, `24h` | `1h0m0s`, `5m0s`, `24h0m0s` | Write the normalised form. `manifests/c1-spire/instance/` already does. |
| `SpireServer.spec.datastore` | the fields you set | plus `connMaxLifetime: 0`, `disableMigration: "false"` | Declare the defaults. Already done in the manifest. |
| `DataScienceCluster` | `managementState` per component | plus status and defaulted components | Use `ServerSideApply=true` in sync-options so Argo CD does not fight over fields it does not own. |

## Installation

### Step 1: Look at the Applications

`gitops/apps/` holds one Argo CD `Application` per manifests directory that is plain kustomize (operators, platform, the Keycloak and SPIRE operators), plus the approver Job. The templated directories (`*.yaml.tmpl`) are not synced directly: Argo CD does not run `envsubst`. Render them once with `scripts/render.sh` into a directory of your fork, or wrap them in a small Helm chart with your `env.sh` values as `values.yaml`, and point an Application there. `gitops/README.md` describes both options.

### Step 2: Apply the Applications

```sh
oc apply -f gitops/apps/
```

### Step 3: Approve, or let the Job approve

If you included `gitops/approve-installplans-job.yaml` in the operators Application, nothing to do. Otherwise `scripts/approve-installplans.sh manifests/a1-operators/pins.txt` by hand, once.

## Verification

```sh
oc get applications -n openshift-gitops
```

Expected output (shape):

```text
NAME                    SYNC STATUS   HEALTH STATUS
agent-security-operators   Synced        Healthy
agent-security-platform    Synced        Healthy
```

An Application that stays `Progressing` on a Subscription is waiting for an InstallPlan approval. An Application that reports `one or more synchronization tasks are not valid` has a CR without `SkipDryRunOnMissingResource`.

## Next step

[Cleanup]({{< relref "agent-security/cleanup" >}}) when you are done; the order there applies under GitOps too, with one addition: delete the Applications with their resources (`cascade`) only after the finalizer-bearing objects are gone, or the Application deletion hangs on them.
