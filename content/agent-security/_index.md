---
title: "CAI Field Manual for Agent Security"
description: "Sandbox an AI agent with NVIDIA OpenShell, give it an attested identity with SPIFFE/SPIRE and Keycloak, and enforce per-tool permissions at the MCP Gateway - on OpenShift, step by step, with every step verified."
linkTitle: "Agent Security"
icon: fa-solid fa-shield-halved
sidebar_root_for: self
outputs: [HTML, RSS, print, markdown, LLMSFULL]
cascade:
  type: docs
  footer_style: slim
---

Guide to running an AI agent on OpenShift so that it cannot reach what it should not, cannot hold a secret, and every tool call is checked against *who asked* and *which agent is asking*.

* Hand-run `oc` and `helm` steps, with the manifests and scripts in this repository
* A verify command with its expected output after every step
* Known issues on the page where you hit them, with workarounds and tracker references
* An example agent (Hermes, the water-plant assistant) and three example tool servers; a reference page on bringing your own

Requires OpenShift 4.19+ with cluster-admin access and an OpenAI-compatible model endpoint.

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

> [!NOTE]
> **Status:** every chapter that creates tenant-level objects was executed end to end on a test cluster (OpenShift 4.22, tenant `agentsec`, December 2026). Chapters that install cluster singletons (operators, the Keycloak and SPIRE instances) were compared against a live cluster but not yet run from zero; each chapter's Version Notes table says which. The from-zero run on a fresh cluster is tracked in `docs/backlog.md`.

## What this is, in plain words

An AI agent is a program that chooses, on its own, which commands to run and which services to call. Two things make that dangerous: it can *reach* anything the machine it runs on can reach, and it *holds* every credential that machine holds. If it is tricked - by a document it reads, a tool result it trusts - it does the attacker's bidding with your access.

This manual fixes both, in two sections.

**Sandbox the agent** puts it in a box. NVIDIA OpenShell runs the agent inside a sandbox with explicit file, kernel and network policy, whose only exits are the doors you open, and keeps every real credential outside the box: the agent is handed a placeholder that only works from inside, and a supervisor swaps in the real key at the door. By the end of that section the agent talks to a model, calls tools through one gateway, and writes its own traces, holding no secret at all. It stands alone as a result.

**Give the agent an identity** adds, one part at a time: the *human's* permissions gating every tool call (Keycloak and the MCP Gateway); an identity for the agent itself - a badge the platform issues because of *where it runs*, not a secret it knows - with Keycloak minting one token that names both the human and the agent so the gateway can insist that **both** are allowed (SPIFFE/SPIRE); and the gateway's verified decision landing inside the agent's own trace, so every action answers *who*.

![The two sections](images/overview-two-sections.svg)

## Getting Started {#getting-started}

Clone the repository and work from its root directory. All commands and file paths in this guide are relative to the cloned repo.

```sh
git clone https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security.git
cd CAI-Field-Manual-Agent-Security
```

Then follow [Before You Start]({{< relref "agent-security/before-you-start" >}}) - it explains every acronym this manual uses, installs the tools, derives every name from `scripts/env.sh`, and checks the cluster.

## Sections and chapters

### Sandbox the agent

Stands alone. At the end: an agent in a box with explicit file, kernel and network policy, calling tools through one gateway and leaving its own traces.

| Chapter | What you get | Time |
| --- | --- | --- |
| [Operators]({{< relref "agent-security/sandbox/operators" >}}) | Agent Sandbox, RHOAI, RHCL and MCP Gateway operators, pinned | 10-20 min |
| [Platform]({{< relref "agent-security/sandbox/platform" >}}) | DataScienceCluster, Kuadrant, MLflow, the network rule that makes the gateway the only door | 10 min |
| [The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) | OpenShell 0.0.116 installed; the model key stored where the agent cannot read it | 10 min |
| [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) | Hermes in a box; DENIED -> allowed; the two kinds of policy; a chatbot with no tools | 15 min |
| [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) | The example plant, three MCP servers, the MCP Gateway; the agent calls tools - unauthenticated | 15 min |
| [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) | One MLflow trace per turn, through a relay | 10 min |
| [Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}}) _(optional)_ | The water-plant console talking to the sandboxed agent | 5 min |

### Give the agent an identity

Three parts, each adding one capability: gate tools on the user (needs the gateway from the first section, not the sandbox), attested agent identity (needs both sections before it), verified provenance (needs the traces and the gate).

| Chapter | What you get | Time |
| --- | --- | --- |
| [Keycloak]({{< relref "agent-security/user-permissions/keycloak" >}}) | RHBK 26.4 with the two features attested identity needs already on | 10 min |
| [The realm]({{< relref "agent-security/user-permissions/realm" >}}) | One role per tool, an operator who holds them, a token you can read | 5 min |
| [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) | The gateway requires a token and checks the role; revoke -> 403 | 15 min |
| [SPIRE]({{< relref "agent-security/agent-identity/spire" >}}) | A badge-issuing authority for workloads; fetch one by hand | 15 min |
| [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) | The sandbox and the gateway hold badges; Keycloak mints a token naming human and agent; no password in the box | 20 min |
| [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) | One more predicate; all four cases proven; revocation semantics | 10 min |
| [The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) | The gateway's decision nested inside the agent's trace | 20 min |

### After that

| Page | Why |
| --- | --- |
| [Appendix: The GitOps way]({{< relref "agent-security/gitops" >}}) | The same manifests through Argo CD, and the three traps |
| [Newer OpenShell (0.1.x)]({{< relref "agent-security/openshell-newer" >}}) | What moved since 0.0.116 - **untested notes** |
| [Experimental: per-tool token minting]({{< relref "agent-security/experimental/per-tool-tokens" >}}) | One token per tool, via a patch to OpenShell that is half verified |
| [Troubleshooting]({{< relref "agent-security/troubleshooting" >}}) | Cross-chapter issues and a triage order |
| [Reference]({{< relref "agent-security/reference" >}}) | The concepts, from zero |
| [Cleanup]({{< relref "agent-security/cleanup" >}}) | Remove it all, in the right order |

## The example

The worked example is **Hermes**, the maintenance assistant of a fictional water-treatment plant, with three MCP servers (`telemetry-mcp`, `maintenance-mcp`, `control-mcp`) in front of a simulated plant API. It was chosen because its tools range from harmless (`get_reservoir_level`) to dangerous (`emergency_shutdown`), which makes permissions worth caring about. Everything Hermes-specific is called out, and [Bring your own agent]({{< relref "agent-security/reference" >}}) lists what to replace.
