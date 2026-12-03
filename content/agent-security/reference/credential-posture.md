---
title: "Credential Posture"
description: "What is inside the sandbox at each stage of the manual, from no token at all, through the operator's password in the box, to a placeholder the proxy replaces with an attested token."
weight: 91
---

What is inside the sandbox at each stage of the manual, from no token at all, through the operator's password in the box, to a placeholder the proxy replaces with an attested token.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The manual adds identity in stages, and the stages are not equally safe. The middle one deliberately puts a password inside the sandbox so that the gate can be demonstrated with an ordinary token before anything attested exists. This page shows the three postures side by side so nobody mistakes the middle one for a destination.

![What is inside the box, stage by stage](images/credential-posture.svg)

## The three stages

| | Sandbox the agent | Gate tools on the user | Attested agent identity |
| --- | --- | --- | --- |
| **In the sandbox** | the model key's placeholder; the token file holds a dummy marker | the model key's placeholder; **the operator's username and password** in `hermes-env.sh`; a 30-minute token in `mcp-tokens/gateway.json`, refreshed by the image's refresher every 5 minutes | the model key's placeholder; a dummy marker in the token file; **no password, no token** |
| **Who obtains the MCP token** | nobody; the gateway is open | the refresher inside the sandbox, by password grant | the supervisor, by two-stage token exchange with its own SVID; the OpenShell gateway holds the operator's token |
| **What the gateway sees** | no `Authorization` header; 200 | `Bearer <operator token>`: `azp = mcp-gateway`, `preferred_username = operator`, 18 roles | `Bearer <exchanged token>`: `sub = operator`, `azp = the sandbox's SPIFFE ID`, roles = operator ∩ agent |
| **What the gateway asks** | nothing | does the operator hold `tool:X`? | does the operator hold `tool:X` **and** is the caller the attested agent? |
| **If the agent is fully compromised** | it can call every tool, as nobody | it can call every tool the operator holds, **and it holds the operator's password**, which also opens the admin console's login for that user | it can call the tools the operator holds and the agent may be delegated, as itself, and it has nothing to leak |
| **Files rendered by** | `prepare-files.sh --stage sandbox` / `--stage tools` | `prepare-files.sh --stage user-token` | `prepare-files.sh --stage attested` |
| **Chapters** | [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}), [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) | [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) | [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) |

## Why the middle stage exists at all

Two reasons, both pedagogical. The gate needs a token to be shown working, and the simplest token is a password grant. And the contrast is the lesson: the middle stage's token has eighteen permissions and no agent in it, so the gateway can only ask about the human, and the human's password sits one prompt injection away from exfiltration. The attested stage keeps the same gate and the same roles and removes the password from the box without the agent noticing anything changed.

If you already have a Keycloak and an MCP Gateway and only want the attested posture, you still need the realm and the two AuthPolicies from the middle section, but you can skip the `--stage user-token` files entirely and go from `--stage tools` to `--stage attested`.

## The constant across all three

The model key is a placeholder in every stage. Whatever the agent does, the real key exists only in the OpenShell gateway's encrypted store and on the wire between the supervisor's proxy and the model endpoint. That is the pattern the attested stage generalises: a credential the agent uses but never holds.
