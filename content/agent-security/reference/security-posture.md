---
title: "Security Posture"
description: "What each section of the manual guarantees, what it does not, which threats are addressed, and the residual risks you accept by following it."
weight: 90
---

What each section of the manual guarantees, what it does not, which threats are addressed, and the residual risks you accept by following it.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A manual that only lists what it protects against is a sales brochure. This page says, for each section, what an attacker who has fully taken over the agent can and cannot do afterwards, which components you are trusting and why, and what the manual's own machinery costs in exposure. Read it before deciding how far along the manual to go.

## The threat this manual is built around

The agent reads untrusted text (documents, tool results, web pages) and acts on it. Assume it will, at some point, do exactly what an attacker's text tells it to. The question each section answers is: *what is the worst that agent can then do?*

## Section by section

| After... | the agent can | the agent cannot | because |
| --- | --- | --- | --- |
| [Sandbox the agent]({{< relref "agent-security/sandbox" >}}) | call the model; call every tool behind the gateway; write under `/sandbox` and `/tmp`; emit its own traces | reach any other host; read files outside the allowed paths; read the model key, the MLflow server's address or any credential; reach an MCP server except through the gateway; run as another user | network rules are default-deny per host, port and binary; Landlock enforces the filesystem in the kernel; the key is a placeholder swapped at egress; the AdminNetworkPolicy closes the direct path to MCP servers |
| [Gate tools on the user]({{< relref "agent-security/user-permissions" >}}) | call only the tools the operator holds a role for | call a tool the operator lacks, even if it asks nicely; call anything without a token | Authorino checks `tool:<name>` in the token's `resource_access` on every `tools/call` and rejects the public listener without a realm JWT |
| [Attested agent identity]({{< relref "agent-security/agent-identity" >}}) | the above, with a token that names it | present the operator's own token (403 even with every role); hold any credential at all; impersonate another sandbox | the final token must carry `azp` = this sandbox's SPIFFE ID, which only a workload attested as that ServiceAccount can obtain; the sandbox holds no password and no token |
| [Verified provenance]({{< relref "agent-security/provenance" >}}) | the above | hide which tool it called, or who it called it for | the gateway writes the verified actor into the access log and into the agent's own trace, from the component that checked the token |

## What you are trusting

| Component | Trusted to | Why that is acceptable here |
| --- | --- | --- |
| The OpenShell supervisor (PID 1 in the sandbox) | enforce the policy from inside the pod and keep the credentials from the agent | it is NVIDIA's code, runs as root with `SYS_ADMIN`, `NET_ADMIN` and `SYS_PTRACE`, and the agent runs as the unprivileged `sandbox` user under Landlock. Compromising it is a container escape, not a prompt injection |
| The OpenShell gateway | hold the model key and the operator's token; perform the intermediate exchange | it is reachable only over mTLS from pods that hold the client certificate (NetworkPolicies limit which), and it never hands the operator token to a sandbox |
| Keycloak | mint tokens honestly; compute the intersection at mint time | it is the identity server for everything already; the intersection cannot be issued wrong because the agent client has `fullScopeAllowed: false` |
| Authorino and the Kuadrant wasm-shim | evaluate the predicates and write the actor | Red Hat Connectivity Link; the policies are three small CEL expressions you can read |
| SPIRE and the kubelet | attest workloads honestly | identity comes from the kernel and the kubelet, not from anything the container says |
| The MCP servers | do what the gateway allowed, and only that | they are behind the gateway and unreachable otherwise; they hold no authorisation logic, so there is nothing in them to get wrong |

## The residual risks, named

* **The privileged SCC on the sandbox ServiceAccount.** Sandbox pods run as root with three capabilities so the supervisor can set up Landlock and the network namespace. Anyone who can create pods as that ServiceAccount in the namespace can run a privileged pod. The manual's RoleBinding is namespaced and the ServiceAccount is the chart's, but admin on the namespace is admin on that ServiceAccount.
* **Two keepers hold passwords.** `operator-token-restamp` reads the operator's password and `role-watch` reads the realm admin's, both from Secrets in the tenant namespace, both to drive password grants against Keycloak. Anyone who can read Secrets in the namespace can read them. They exist because the OpenShell gateway is registered with mTLS rather than OIDC, so the native `--from-oidc-token` path is unavailable; see [Token lifetimes]({{< relref "agent-security/reference/token-lifetimes" >}}).
* **The gate-on-the-user stage puts the operator's password in the sandbox.** By design, so the gate can be shown with a plain token first. Do not stop there for anything real; the attested stage removes it. [Credential posture]({{< relref "agent-security/reference/credential-posture" >}}) draws the arc.
* **The agent's MLflow token is long-lived and inside the box.** It can create and update experiments in one workspace. A compromised agent could write misleading traces, not read anyone else's.
* **The AdminNetworkPolicy is cluster-scoped and selects by label.** It protects every namespace labelled `agent-security/tenant=true` and nothing else; a tenant namespace without the label has MCP servers reachable from any pod in the cluster, because the MCP lifecycle operator's own NetworkPolicy allows that.
* **Revocation lags by up to the token cache.** Without the role watch, a revoked role keeps working for up to `cache_ttl_seconds` (300). With it, until the next call after the re-stamp.
* **The example's API is unauthenticated.** Identity stops at the MCP server; the plant does not know who asked. That is the example's choice, and the actor header is there for your API to read if yours should.
* **The console passes no human identity.** The "operator" is a persona whose roles you grant and revoke; there is no login. A real deployment would put a login in front and bind the stored operator token to the logged-in user.
* **The per-tool narrowing is per group, not per call.** The exchanged token carries every tool the agent may be delegated and the operator holds, not just the one in flight. The experimental chapter covers what it would take to change that.
* **Tech Preview and preview features.** The MCP Gateway operator is Tech Preview; Keycloak's SPIFFE client authentication is preview; the role watch and the re-stamp are prototypes. The honesty markers in the chapters are there to stay until those change.

## What is deliberately out of scope

Model-side defences (guardrails, prompt filtering), rate limiting, egress to the public internet for web search, multi-cluster federation, and human login in front of the agent. Each is compatible with this design; none is required by it.
