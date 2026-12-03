---
title: "Before You Start"
description: "The words and acronyms this manual uses, the tools on your workstation, the names this manual derives once, and the one external input you must bring: a model endpoint."
weight: 5
---

The words and acronyms this manual uses, the tools on your workstation, the names this manual derives once, and the one external input you must bring: a model endpoint.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

This manual puts a lot of pieces together, and each piece comes with its own vocabulary. This page is where the vocabulary is explained once, so every later chapter can use a word and expect you to know it. It then installs the handful of command-line tools you need, derives every name the manual uses from one short word of your choosing, and checks that your cluster and your model endpoint are ready. Nothing on this page changes the cluster.

## The words you will meet {#glossary}

Each table groups the terms of one layer. The last column says why the term matters in *this* manual; if you only read one column, read that one.

### The agent and its tools

| Term | Stands for, or is | In plain words | Why it is here |
| --- | --- | --- | --- |
| **AI agent** | | A program that uses a language model to decide, on its own, which commands to run and which services to call, in a loop, until a task is done. | The thing being secured. It can be talked into anything by the text it reads, so its reach has to be limited by the platform, not by the prompt. |
| **LLM** | Large Language Model | The model behind the agent. Reached over an HTTP API; in this manual an OpenAI-compatible endpoint you bring. | The one external input. Its API key is the first secret the sandbox keeps out of the agent's hands. |
| **MCP** | Model Context Protocol | A standard way for an agent to discover and call tools over HTTP: `initialize`, `tools/list`, `tools/call`. | Every tool the agent uses speaks MCP, which is what makes it possible to put one checkpoint in front of all of them. |
| **MCP server** | | A small service that exposes a few tools over MCP. The example ships three (telemetry, maintenance, control). | What the agent acts *through*. The servers hold no authorization logic of their own. |
| **MCP Gateway** | | A single MCP endpoint that federates many MCP servers into one tool list and routes each call to the right server. Here: the Red Hat MCP Gateway operator (Tech Preview) on top of Red Hat Connectivity Link. | The one door to every tool. Authentication, authorization and the audit record all live here, once, for all servers. |
| **Hermes** | | The example agent (an open-source general-purpose agent), run from a container image that also carries a small start script. | The worked example. Everything specific to it lives under `examples/hermes/`; the manual tells you what to swap for your own agent. |
{.glossary}

### OpenShift and operators

| Term | Stands for, or is | In plain words | Why it is here |
| --- | --- | --- | --- |
| **Operator** | | A controller that installs and manages a piece of software on OpenShift, driven by custom resources. | Every component below arrives as an operator. |
| **OLM, Subscription, CSV, InstallPlan** | Operator Lifecycle Manager, ClusterServiceVersion | OLM installs operators. A *Subscription* says which operator and channel you want; a *CSV* is one installed version; an *InstallPlan* is the proposal to install or upgrade one. | The manual pins versions and sets approval to *Manual*, so an unattended catalog refresh cannot move you off the tested versions. `scripts/approve-installplans.sh` approves only what is pinned. |
| **CRD / CR** | Custom Resource Definition / Custom Resource | A new object type an operator adds to Kubernetes, and one object of that type. | `Sandbox`, `MCPServer`, `AuthPolicy`, `Keycloak`, `SpireServer` are all CRs. |
| **RHOAI** | Red Hat OpenShift AI | The AI platform operator. The manual uses three of its components: the Gateway API class (`aigateway`), the MCP server lifecycle operator, and MLflow. | It runs the example's MCP servers, provides the Gateway the MCP Gateway rides on, and stores the agent's traces. |
| **DSC** | DataScienceCluster | RHOAI's one CR that switches its components on and off. | Where `aigateway`, `mcplifecycleoperator` and `mlflowoperator` are turned on. |
| **RHCL / Kuadrant** | Red Hat Connectivity Link, and its upstream project | Policy for Gateway API gateways: authentication, authorization, rate limits, as Kubernetes objects. | Provides `AuthPolicy`, the object that makes the MCP Gateway check tokens and roles. |
| **Authorino** | | Kuadrant's authorization service. Envoy asks it, per request, "may this pass?" and it answers from the policy. | The component that actually verifies the token and evaluates the predicates. Its log is where denials are explained. |
| **Gateway API, Gateway, HTTPRoute** | | The Kubernetes standard for ingress gateways. A *Gateway* is a running proxy with listeners; an *HTTPRoute* says which traffic goes to which Service. | The MCP Gateway is a Gateway with two listeners and one HTTPRoute per MCP server. |
| **Envoy, Istio** | | Envoy is the proxy a Gateway runs; OpenShift's gateway controller manages it with Istio. | Policies and the provenance log attach to this Envoy. |
| **NetworkPolicy, ANP** | AdminNetworkPolicy | Who may talk to whom on the cluster network. A NetworkPolicy is namespaced and additive; an ANP is cluster-wide and evaluated first, so its Deny wins. | The ANP is what makes the gateway the *only* way to reach an MCP server; a NetworkPolicy alone cannot, because the MCP lifecycle operator adds an allow-all one. |
| **SCC** | Security Context Constraints | OpenShift's rules for what a pod may do (run as root, which capabilities). | Sandbox pods need the `privileged` SCC so the supervisor can set up Landlock and the network namespace; the gateway does not. |
| **Service CA** | | A certificate authority OpenShift runs for in-cluster services; it can issue a certificate to any Service on request. | Keycloak and MLflow serve certificates from it. The sandbox's proxy does not trust it, which is why a relay exists. |
| **Route** | | OpenShift's way to expose a Service on a public hostname. | Keycloak, the SPIRE discovery endpoint and the example console each get one. |
{.glossary}

### The sandbox (OpenShell)

| Term | Stands for, or is | In plain words | Why it is here |
| --- | --- | --- | --- |
| **OpenShell** | | NVIDIA's open-source runtime for running agents in sandboxes with explicit policy. | The box. |
| **OpenShell gateway** | | OpenShell's control plane: creates sandboxes, stores credentials, holds and distributes policy. One per team, installed with Helm. | Where the real secrets live. The CLI talks to it over mTLS. |
| **Supervisor** | | The first process in every sandbox. Enforces the policy from inside: filesystem, kernel, network, and the credential swap at the door. | The enforcement point. Everything the agent does passes through it. |
| **Sandbox** | | One pod created by the gateway for one agent, with a policy. | Where the agent runs. |
| **Policy** | | What a sandbox may do. *Static* rules fixed at creation (`filesystem_policy`, `landlock`, `process`) and *dynamic* rules changed while it runs (`network_policies`, `network_middlewares`). | The sandbox chapter is about these. A new sandbox has no network at all until a rule opens a door. |
| **Landlock** | | A Linux kernel feature that restricts which paths a process tree may read or write, and cannot be undone from inside. | How the filesystem rules are enforced by the kernel rather than by a wrapper. |
| **Provider, profile** | | A *provider* is a credential stored in the gateway. A *profile* describes a kind of provider: which hosts it may be sent to, under which header, and how it is obtained. | The model key and the MCP token are providers. The agent never receives either. |
| **Placeholder** | | The opaque string a sandbox gets instead of a credential (`openshell:resolve:env:...`). The supervisor swaps it for the real value only on requests to the profile's hosts. | The mechanism that lets an agent use a key it cannot read or leak. |
| **Token grant** | | A profile that does not store a credential but mints one per request, here by exchanging a stored user token for a fresh one with the sandbox's own identity. | How the agent gets an MCP token that names both the human and the agent, without holding any secret. |
| **OCSF audit log** | Open Cybersecurity Schema Framework | The format of the supervisor's log: one line per network connection or HTTP request, `ALLOWED` or `DENIED`, with the policy that decided. | Where you watch the box work: `openshell logs <sandbox> --source sandbox`. |
| **OpenShell CLI** | | The `openshell` command. In this manual it runs either inside a small pod in the cluster (the *Pod* variant) or on your workstation. | How you create sandboxes, upload files, change policy. |
{.glossary}

### Identity

| Term | Stands for, or is | In plain words | Why it is here |
| --- | --- | --- | --- |
| **Keycloak / RHBK** | Red Hat build of Keycloak | An identity server: users, roles, clients, and the signed tokens that carry them. | Holds who may use which tool, and mints every token the gateway checks. |
| **Realm** | | One self-contained tenant inside Keycloak, with its own users, roles and clients. | The manual creates one per tenant; nothing it does touches another realm. |
| **Client** | | An application registered in a realm that can obtain tokens, or that tokens are issued *for*. | The public client humans log in through, one bearer-only client per MCP server (the home of its tool roles), and later the broker and agent clients. |
| **Role** | | A named permission a user holds. Here one role per tool: `tool:<name>`, under the client named after the server. | The unit of permission the gateway checks: `('tool:' + tool) in resource_access[server].roles`. |
| **OAuth 2.0, OIDC** | OpenID Connect | The protocols for obtaining tokens and for publishing an issuer's public keys so anyone can verify them. | How the gateway verifies a token it has never seen: it fetches the realm's keys from a well-known URL. |
| **JWT, claims** | JSON Web Token | A signed token whose body is a set of named fields: `iss` (who issued it), `sub` (who it is about), `azp` (which client obtained it), `aud` (who it is for), `exp` (when it dies), `jti` (its id), `resource_access` (roles per client). | Every decision in this manual reads one of these fields. `scripts/decode-jwt.sh` shows them. |
| **Password grant** | | The simplest way to get a token: send a username and password to the realm. | How a human, and in the middle section the agent acting as that human, gets a token. |
| **Token exchange** | RFC 8693 | Hand the realm a token you hold and get back a new one with a different audience or acting party. | The two-stage exchange that produces a token naming both the operator (`sub`) and the agent (`azp`). |
| **SPIFFE, SPIFFE ID** | Secure Production Identity Framework For Everyone | A standard identity for software: `spiffe://<trust domain>/ns/<namespace>/sa/<serviceaccount>`. | The agent's own name. It is also the agent client's id in Keycloak and the value the gateway compares `azp` against. |
| **SPIRE, SVID** | SPIFFE Runtime Environment; SPIFFE Verifiable Identity Document | SPIRE issues SVIDs: short-lived certificates (X.509-SVID) or tokens (JWT-SVID) that prove a SPIFFE ID, based on where the workload runs. | The badge the sandbox proves itself with. Nothing to distribute, nothing to leak; it expires in minutes. |
| **Attestation** | | SPIRE checking a workload's identity from facts the platform knows (node, namespace, ServiceAccount) rather than from a secret the workload presents. | Why an SVID cannot be stolen and reused elsewhere. |
| **Trust domain** | | The name space all SPIFFE IDs of one SPIRE installation share (here `agentops.lab`). | Fixed on purpose: it is part of every identity, so it must survive cluster rebuilds. |
| **Workload API, CSI driver** | Container Storage Interface | The socket a workload asks for its SVID on, mounted into the pod as a `csi.spiffe.io` volume. | How the gateway and the sandbox get their badges with one Helm value. |
| **ZTWIM** | Zero Trust Workload Identity Manager | Red Hat's operator that installs and runs SPIRE on OpenShift. | How SPIRE arrives, as five `cluster` CRs. |
| **OIDC discovery, JWKS** | JSON Web Key Set | The `/.well-known/openid-configuration` document and the `/keys` it points at, which let anyone verify an issuer's tokens. | How Keycloak verifies a JWT-SVID without understanding SPIFFE: SPIRE's discovery provider publishes one. |
| **Delegation broker** | | This manual's name for the Keycloak client the OpenShell gateway authenticates as (with its SVID) when it exchanges the stored operator token. | One gateway can act for any number of users; it is emphatically not "the agent". |
| **CEL** | Common Expression Language | The small expression language `AuthPolicy` predicates are written in. | Every rule the gateway enforces is a CEL expression over the request headers and the token's claims. |
{.glossary}

### Observability

| Term | Stands for, or is | In plain words | Why it is here |
| --- | --- | --- | --- |
| **MLflow** | | An experiment tracker with a trace store, here run by RHOAI. | Where the agent's traces, and later the gateway's verified decisions, land. |
| **OpenTelemetry, OTLP** | OpenTelemetry Protocol | The standard for emitting traces, and its wire format. | Both the agent's plugin and the gateway's Envoy speak it. |
| **Trace, span** | | A trace is one unit of work (one agent turn); a span is one step inside it, with a parent. | The provenance chapter files the gateway's span under the agent's tool span, so one tree answers "what did it do, and for whom". |
| **Collector** | OpenTelemetry Collector | A relay that receives spans, filters and re-labels them, and exports them. | Sits between Envoy (which cannot read a rotating token) and MLflow (which demands one). |
| **Provenance** | | The verified record of *who* did *what*: the human, the agent, the tool, from the component that checked the token. | The last section's deliverable. |
{.glossary}

### Tooling in this manual

| Term | Is | In plain words | Why it is here |
| --- | --- | --- | --- |
| `oc`, `helm` | | The OpenShift CLI and the Kubernetes package manager. | Everything is applied with one or the other. |
| `envsubst` | | Replaces `${VAR}` in a file with the variable's value. From the `gettext` package. | `*.yaml.tmpl` files become manifests this way, through `scripts/render.sh`. |
| **kustomize** | | Groups plain manifests into directories you apply with `oc apply -k`. | The operator and platform directories. |
| `scripts/env.sh` | | The one file every name is derived in. | Source it first in every shell. |
| **Tenant** | | The short word you choose (default `agentsec`) that prefixes every object the manual creates. | Two readers can share a cluster. |
| **Pod variant, Workstation variant** | | Where the OpenShell CLI runs: in a pod in the cluster (tested), or on your workstation (untested on this manual's gateway version). Switch at the top of each page. | The commands are the same; only where you type them differs. |
{.glossary}

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShift | 4.22.22 | Tested. The manual should work on 4.19 or later; the MCP Gateway operator requires Gateway API, which OpenShift ships from 4.19. |
| `oc` | 4.22 | Any `oc` that matches your cluster. |
| Helm | 3.x | For the OpenShell chart only. |
| OpenShell CLI | 0.0.116 | Must equal the gateway's chart version. Needed on your workstation only for the Workstation variant. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02 with tenant `agentsec` | `scripts/preflight.sh` output below is what was seen. |

## Prerequisites

* An OpenShift cluster, 4.19 or later, and `oc` logged in as a user with `cluster-admin`. Several chapters create cluster-scoped objects (operators, an AdminNetworkPolicy, SPIRE).
* A default StorageClass. SPIRE and Keycloak need persistent volumes.
* Access to the `redhat-operators` catalog (the cluster must be able to pull from `registry.redhat.io`).
* A model endpoint that speaks the OpenAI chat API: a base URL ending in `/v1`, a model name, and an API key. Any OpenAI-compatible server works; the test cluster used a hosted Qwen model.
* On your workstation: `oc`, `helm`, `jq`, `python3`, `curl` and `envsubst`.

## Installation

### Step 1: Install the tools

On Fedora or RHEL:

```sh
sudo dnf install -y gettext jq python3 curl
# oc and helm: https://console.redhat.com/openshift/downloads
```

On macOS with Homebrew:

```sh
brew install gettext jq python3 helm openshift-cli
```

The OpenShell CLI is only needed for the Workstation variant. Its version must equal the gateway's (0.0.116):

```sh
curl -fsSL https://github.com/NVIDIA/OpenShell/releases/download/v0.0.116/openshell-x86_64-unknown-linux-musl.tar.gz | tar -xz openshell
sudo install -m 0755 openshell /usr/local/bin/openshell
openshell --version
```

### Step 2: Clone the repository and derive the names

```sh
git clone https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security.git
cd CAI-Field-Manual-Agent-Security
oc login ...            # as cluster-admin
source scripts/env.sh
```

`env.sh` reads the cluster's apps domain, takes one word (`TENANT`, default `agentsec`) and derives everything else from it. It prints what it derived:

```text
DOMAIN                 apps.ocp.<cluster>.example.com
TENANT                 agentsec
NS                     agentsec-agentops
OPENSHELL_RELEASE      agentsec-openshell
KC_HOST                sso.apps.ocp.<cluster>.example.com
REALM                  agentsec
TRUST_DOMAIN           agentops.lab
SPIRE_OIDC_HOST        spire-oidc.apps.ocp.<cluster>.example.com
BROKER_SPIFFE_ID       spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell
AGENT_SPIFFE_ID        spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
MCP_GATEWAY_HOST       mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local
OPENSHELL_GATEWAY_URL  https://agentsec-openshell.agentsec-agentops.svc.cluster.local:8080
MODEL_BASE_URL         <unset>
MODEL_NAME             <unset>
SANDBOX_NAME           <unset - source an examples/*/env.sh>
AGENT_IMAGE            <unset - source an examples/*/env.sh>
```

To use a different word, `TENANT=team-a source scripts/env.sh`. Two names are worth knowing now because they become identities later: the Helm release name must contain `openshell` (the chart derives the sandbox ServiceAccount from it), and the trust domain is fixed rather than derived from the cluster, so that an identity survives a cluster rebuild.

> [!NOTE]
> Every `*.yaml.tmpl` file in `manifests/` is rendered with `scripts/render.sh <file> | oc apply -f -`. It substitutes exactly the variables `env.sh` exports and nothing else, so a `$HOME` inside a pod's inline script survives. Plain `envsubst` would not.

### Step 3: Bring the model

Export the three values for your model endpoint. The key is never written to disk by any script in this repository; it goes straight into the OpenShell gateway's encrypted store in the [OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) chapter.

```sh
export MODEL_BASE_URL=https://<your-model-host>/v1
export MODEL_NAME=<model-name>
export MODEL_API_KEY=<your key>
```

Check it answers:

```sh
curl -s -H "Authorization: Bearer $MODEL_API_KEY" "$MODEL_BASE_URL/models" | jq -r '.data[].id'
```

### Step 4: Pick the example

The worked example is Hermes with three water-plant MCP servers. Its values live in one file; source it after `env.sh` in every shell where you run the example's steps:

```sh
source examples/hermes/env.sh
```

It sets the sandbox name, the agent and CLI images, the binaries the sandbox's network rules apply to, and the three MCP servers. To run your own agent instead, copy the directory and change those values; [Bring your own agent]({{< relref "agent-security/reference" >}}) lists what else to look at.

## Verification

```sh
scripts/preflight.sh
```

Expected output:

```text
tools
  ok    oc
  ok    helm
  ok    jq
  ok    python3
  ok    envsubst
  ok    curl
  note  openshell CLI not on this machine (fine for the Pod variant)
cluster
  ok    logged in as admin to https://api.ocp.<cluster>.example.com:6443
  ok    cluster-admin-ish (can create namespaces)
  info  OpenShift 4.22.22
  ok    apps domain apps.ocp.<cluster>.example.com
  ok    redhat-operators catalog reachable
  ok    default StorageClass gp3-csi
inputs
  ok    MODEL_BASE_URL https://<your-model-host>/v1
  ok    MODEL_NAME <model-name>
  ok    MODEL_API_KEY set (not shown)
  ok    AGENT_IMAGE quay.io/rlundber/waterplant-hermes:test3

16 ok, 0 missing
```

A `MISSING` line names what to fix. The script exits non-zero until everything is present.

## Next step

[Operators]({{< relref "agent-security/sandbox/operators" >}}) installs the four operators the sandbox section needs. If you would rather let a script run a whole section, see [Automated Setup]({{< relref "agent-security/quick-start" >}}).
