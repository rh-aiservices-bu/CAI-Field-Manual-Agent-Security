---
title: "Automated Setup"
description: "One script that runs the manual's sections in order, with the same status gates the chapters use."
weight: 8
---

One script that runs the manual's sections in order, with the same status gates the chapters use.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The chapters show every step so that you can see what each one does and check it. Once you have read them, you may want the same result without typing it all again: a new tenant on the same cluster, a rebuild after a cluster was recycled, a demo environment. `scripts/install.sh` runs the chapters' steps in order, one section at a time, and stops at the first check that does not match. `scripts/verify.sh` runs only the checks. Neither does anything a chapter does not; they are the chapters, as a script.

The words used below are explained in the [glossary]({{< relref "agent-security/before-you-start#glossary" >}}).

> [!WARNING]
> **Status.** The two scripts were written after the chapters were validated by hand and have not yet been run end to end as a script. Until the changelog says otherwise, treat a clean run as something to confirm against the chapter's Verification sections, not as proof.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| `scripts/install.sh`, `scripts/verify.sh` | this repository | Same commands as the chapters; `--section` picks one of the four sections. |
| Validation status | `verify.sh` executed on the test cluster (ttb76) 2026-12-02 against tenant `agentsec`: 53 ok, 0 failed. `install.sh` dry-run only; its steps are the chapters' commands, each executed by hand on the same cluster. | The first unattended end-to-end run is pending a fresh cluster (`docs/backlog.md`). |

## Prerequisites

* Everything in [Before You Start]({{< relref "agent-security/before-you-start" >}}): tools, `source scripts/env.sh`, the model variables, `scripts/preflight.sh` clean.
* For the user-permissions and identity sections, two passwords of your choosing exported as `KC_REALM_ADMIN_PASSWORD` and `OPERATOR_PASSWORD`. The script creates the realm with them and stores them as Secrets for the keeper Deployments; it never writes them to disk itself.
* The cluster-scoped prerequisites of each section already in place, or `cluster-admin` so the script can create them: the operators ([Operators]({{< relref "agent-security/sandbox/operators" >}})), Keycloak ([Keycloak]({{< relref "agent-security/user-permissions/keycloak" >}})), SPIRE ([SPIRE]({{< relref "agent-security/agent-identity/spire" >}})). The script detects what exists and skips it.

## Installation

### Step 1: Source the names and the example

```sh
source scripts/env.sh
source examples/hermes/env.sh
export MODEL_BASE_URL=... MODEL_NAME=... MODEL_API_KEY=...
export KC_REALM_ADMIN_PASSWORD=... OPERATOR_PASSWORD=...
```

### Step 2: Run a section

The sections match the manual's structure and must run in this order the first time:

```sh
scripts/install.sh --section sandbox      # Operators .. Connect a UI
scripts/install.sh --section user         # Keycloak .. Gate tools on the user
scripts/install.sh --section identity     # SPIRE .. Enforce user and agent
scripts/install.sh --section provenance   # The verified actor in MLflow
```

Each section prints the chapter it is on, runs that chapter's commands, and then that chapter's verification. A verification that fails stops the script with the chapter's name, so you can open the chapter and continue from its Verification section by hand. Re-running a section is safe: every step is idempotent (`oc apply`, `helm upgrade --install`, `openshell ... || update`). Cluster singletons that already exist (operators, the DataScienceCluster, Kuadrant, MLflow, a Keycloak, SPIRE) are detected and skipped with an "already present" line, which is also how the script was validated on the shared test cluster.

Options:

| Flag | Effect |
| --- | --- |
| `--section <name>` | required; one of `sandbox`, `user`, `identity`, `provenance` |
| `--from <chapter>` | start at a chapter inside the section (its slug, e.g. `tools-through-the-gateway`) |
| `--dry-run` | print the commands without running them |

### Step 3: Verify

```sh
scripts/verify.sh                 # every section that is installed
scripts/verify.sh --section user  # one section
```

`verify.sh` runs the same checks the chapters' Verification sections run and prints one line per check. It exits non-zero if any check fails. It is also what the `verify-guide` skill ([AI-Assisted Installation and Verification]({{< relref "agent-security/claude-code" >}})) calls.

## Verification

Expected output of `scripts/verify.sh` on the test cluster (tenant `agentsec`, 2026-12-02), every section installed:

```text
operators
  ok    CSV agent-sandbox-operator.v0.9.0 Succeeded
  ok    CSV rhods-operator.3.5.0 Succeeded
  ok    CSV rhcl-operator.v1.4.3 Succeeded
  ok    CSV authorino-operator.v1.4.3 Succeeded
  ok    CSV limitador-operator.v1.4.2 Succeeded
  ok    CSV dns-operator.v1.4.2 Succeeded
  ok    CSV mcp-gateway.v0.7.1 Succeeded
platform
  ok    DataScienceCluster/default-dsc Ready
  ok    Kuadrant/kuadrant Ready
  ok    MLflow/mlflow has a Deployment in redhat-ods-applications
  ok    AdminNetworkPolicy agent-security-mcp-servers-gateway-only present
openshell
  ok    gateway pod agentsec-openshell-0 Ready
  ok    openshell-cli Deployment Ready
  ok    provider model in the gateway
sandbox
  ok    sandbox pod default--hermes Ready
  ok    policy of hermes has the model_endpoint rule
tools
  ok    Gateway mcp-gateway Programmed
  ok    MCPGatewayExtension mcp-gateway Ready
  ok    registration control-mcp Ready with 7 tools
  ok    registration maintenance-mcp Ready with 5 tools
  ok    registration telemetry-mcp Ready with 6 tools
  ok    ANP blocks the direct path to control-mcp:8080 from the CLI pod (HTTP 000)
  ok    gateway answers an unauthenticated initialize with 401 (got 401; AuthPolicy present)
tracing
  ok    mlflow-relay Deployment Ready
  ok    ServiceAccount agent-tracing with its Role
  ok    experiment agentsec exists in MLflow (in-cluster lookup)
console
  ok    agent-relay Deployment Ready
  ok    console route https://water-plant-ui-agentsec-agentops.apps.ocp.<cluster>.example.com answers 200
realm
  ok    realm agentsec discovery document
  ok    operator token carries resource_access (tool roles)
gate
  ok    AuthPolicy mcp-auth-policy Accepted and Enforced
  ok    AuthPolicy mcp-authz-policy Accepted and Enforced
  ok    gateway answers an unauthenticated initialize with 401 (got 401)
  ok    broker advertises the realm (.well-known/oauth-protected-resource)
spire
  ok    zerotrustworkloadidentitymanager/cluster present and Ready
  ok    spireserver/cluster present and Ready
  ok    spireagent/cluster present and Ready
  ok    spiffecsidriver/cluster present and Ready
  ok    spireoidcdiscoveryprovider/cluster present and Ready
  ok    SPIRE OIDC discovery at https://spire-oidc.apps.ocp.<cluster>.example.com
  ok    SPIRE bundle has keys
identity
  ok    gateway pod mounts csi.spiffe.io
  ok    sandbox pod mounts csi.spiffe.io
  ok    provider mcp in the gateway
  ok    realm has client delegation-broker
  ok    realm has the agent client spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
  ok    operator-token-restamp Deployment Ready
  ok    operator-token-restamp last log line says re-stamped
intersection
  ok    mcp-authz-policy requires azp == spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
  ok    role-watch Deployment Ready
provenance
  ok    mcp-provenance-collector Ready 2/2
  ok    EnvoyFilter mcp-provenance-accesslog present
  ok    mcp-authz-policy writes x-agent-actor on success

53 ok, 0 failed
```

A failed check prints `FAIL` with the object it looked at; a check that needs a password or token you did not export prints `skip`.

## Next step

If the run stopped, open the chapter it named. If it finished, the [Demos]({{< relref "agent-security/demos" >}}) show the result in a few minutes, and [Cleanup]({{< relref "agent-security/cleanup" >}}) removes it in the right order.
