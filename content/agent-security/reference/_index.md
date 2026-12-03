---
title: "Reference"
description: "The concepts behind the manual, from zero: SPIFFE and SPIRE, the JWT-SVID, the token flow, Keycloak's trust, the gateway's policy, every identifier and lifetime, the security posture, and how to bring your own agent."
weight: 80
linkTitle: "Reference"
---

The concepts behind the manual, from zero: SPIFFE and SPIRE, the JWT-SVID, the token flow, Keycloak's trust, the gateway's policy, every identifier and lifetime, the security posture, and how to bring your own agent.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The chapters tell you what to type. These pages explain why it works, so you can defend the design to someone else, debug it when a chapter's step does not behave, or adapt it to your own agent. Nothing here needs a cluster. Start with the interactive guide below if you want the picture before the detail; the words it uses are defined in the [glossary]({{< relref "agent-security/before-you-start#glossary" >}}).

## The interactive guide

Attestation step by step, the two-stage token exchange, a clickable JWT-SVID with its five-minute countdown, and the gateway's allow-or-403 decision as a toggle. Same content as the pages below, condensed.

{{< visualizer file="visualizers/agent-security-explained.html" label="interactive guide to workload identity for agents" embed="true" >}}

## Concepts

| Page | What it explains |
| --- | --- |
| [SPIFFE and SPIRE]({{< relref "agent-security/reference/spiffe-spire-concepts" >}}) | Trust domain, SPIFFE ID, the two kinds of SVID, node and workload attestation, with a passport-office analogy |
| [ZTWIM resources]({{< relref "agent-security/reference/ztwim-resources" >}}) | The five `cluster` CRs, what each deploys, the values that must match, `ClusterSPIFFEID`, the OIDC bridge |
| [The token flow]({{< relref "agent-security/reference/token-flow" >}}) | How a sandbox gets an SVID and trades it, through the OpenShell gateway, for a Keycloak token it never holds |
| [JWT-SVID anatomy]({{< relref "agent-security/reference/jwt-svid-anatomy" >}}) | The three tokens on the path side by side, each claim's job, which claim the gateway tests, and the `act` claim that is not here yet |
| [Keycloak's trust]({{< relref "agent-security/reference/keycloak-trust" >}}) | Who verifies whom with which key; the `spiffe` identity provider and the `federated-jwt` authenticator; version status |
| [The gateway's policy]({{< relref "agent-security/reference/mcp-gateway-authorino" >}}) | Two listeners, two hops, the intersection predicate, why one token and not two, and where the intersection really lives |

## The system as built

| Page | What it covers |
| --- | --- |
| [Architecture]({{< relref "agent-security/reference/architecture" >}}) | One tool call hop by hop, and what runs where |
| [Token lifetimes]({{< relref "agent-security/reference/token-lifetimes" >}}) | Every credential, its purpose, its lifetime, what renews it |
| [Identifiers]({{< relref "agent-security/reference/identifiers" >}}) | Every name that is an identity, and where each must match |
| [Security posture]({{< relref "agent-security/reference/security-posture" >}}) | What each section guarantees, what it does not, and the residual risks |
| [Credential posture]({{< relref "agent-security/reference/credential-posture" >}}) | What is inside the box at each stage of the manual |
| [Bring your own agent]({{< relref "agent-security/reference/bring-your-own-agent" >}}) | What to replace from the example and what stays |
