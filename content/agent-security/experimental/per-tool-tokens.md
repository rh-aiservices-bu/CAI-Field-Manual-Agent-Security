---
title: "EXPERIMENTAL: Per-Tool Token Minting"
description: "A patch to OpenShell that mints a differently-scoped token per MCP tool. Gateway half proven, supervisor half not. Read the two silent-downgrade hazards before deploying it."
weight: 71
---

A patch to OpenShell that mints a differently-scoped token per MCP tool. Gateway half proven, supervisor half not. Read the two silent-downgrade hazards before deploying it.

> [!WARNING]
> **EXPERIMENTAL.** The code described here is an uncommitted patch on a personal fork of OpenShell, built into three images under a personal registry. Half of it is verified on a cluster. Deploying it on a gateway you rely on is not recommended; the hazards section says why.

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

In the [attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) chapter the token the agent presents carries every tool role the operator holds *and* the agent may be delegated. That is the intersection, and it is already a good place to be. The next step would be smaller still: a token that carries only the one tool being called, so that a leaked or replayed token could do one thing rather than eighteen.

OpenShell cannot do that today, for a plain reason. It picks which credential to mint by the request's *host, port and path*, and every MCP tool call goes to the same path (`/mcp`) with the tool named inside the body. One endpoint can therefore only ever mint one set of scopes. The patch described here teaches OpenShell to read the tool name out of the body it already parses and to use it when picking the credential. It is built, published, and only half verified. The words used here are explained in the [glossary]({{< relref "agent-security/before-you-start#glossary" >}}).

![What per-tool narrowing changes in the exchange](images/per-tool-exchange.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShell base | 0.0.116 (`d1155aa70`) | The patch is on branch `per-tool-scopes` of the fork, based on this tag, because it is what the manual's gateway runs. Upstream `main` is hundreds of commits ahead; upstreaming means a port. |
| Images | `quay.io/rlundber/openshell-{gateway,supervisor,cli}:per-tool-2` | Public. All three report `--version 0.0.0`; only the digest distinguishes them from stock. |
| Validation status | **gateway and CLI half proven on one cluster; supervisor half not proven** | See [Where it stands](#where-it-stands). Not run on this manual's test tenant. |

## What the patch changes

Six files, about 530 lines, in the fork. The notes under `experimental/per-tool/` carry the full description; the shape is:

* The provider profile's `token_grant.audience_overrides` entries gain two optional fields, `mcp_method` and `mcp_name`, so one endpoint can declare several overrides that differ only by tool.
* The gateway's credential key gains a self-describing fifth field, `mcp=tools/call/<tool>`. A key without it carries no constraint, so existing profiles are unaffected.
* The supervisor captures the tool name where it already parses the JSON-RPC body, passes it to the credential matcher, and prefers the most specific match: tool-qualified over method-qualified over unqualified.
* Two deliberate limits: a tool-qualified key never matches non-MCP traffic, and JSON-RPC *batches* (which can name several tools) fall back to the unqualified key rather than minting the most-privileged token for all of them.

With it, the exchange in the identity chapter would differ in one place: the `scopes` requested per exchange would be `tool-<name>` for the tool in flight instead of the agent client's whole default set, and the token would carry one role.

## Where it stands {#where-it-stands}

**Proven on a cluster** (the workshop's, not this manual's tenant):

* The profile validator fix. The stock validator rejected every per-tool profile as a three-way ambiguity, because it compared overrides on host, port and path only; the patched one compares selectors too. Shown differentially: same profile, stock CLI gives three errors, patched CLI passes.
* The full gateway round trip: import, storage in the gateway's protobuf, export with all three overrides and their selectors intact.
* Delivery of the patched supervisor to a new sandbox through the chart's `supervisor.image.*` values.
* The unit tests: 134 in the providers crate, 19 in the supervisor network crate.

**Not proven:** the supervisor selecting the tool-qualified key at egress. A `tools/call` through the probe sandbox returned 403, not 502. A failed token grant returns 502, so 403 means no injection was attempted: the endpoint binding was not active. Three things stood in the way when the work was paused: the probe provider held a dummy subject token; the test realm had no per-tool scopes to issue against; and the probe endpoint was not credential-bound, most likely because of the protocol setting described next.

## The two hazards

### Issue 1: `protocol: rest` silently disables the whole feature {#issue-1}

**Issue:** OpenShell design, not a bug in the patch; relevant to any body-aware credential selection. **Status:** understood, not yet fixed in the manual's own profile.

### Symptoms

All three patched images deployed, a per-tool profile imported and bound, and every tool call still minted with the unqualified override: scoping looks configured and is inert.

### Diagnosis

JSON-RPC bodies are parsed only when the endpoint's protocol is in the JSON-RPC family (`jsonrpc` or `mcp`). This manual's profile (`profiles/mcp-token-exchange-profile.yaml.tmpl`) declares `protocol: rest` on the MCP Gateway endpoint, so the tool name is never captured and every call falls through.

```sh
grep -n "protocol:" profiles/mcp-token-exchange-profile.yaml.tmpl
```

### Workaround

Declare `protocol: mcp` on that endpoint. `mcp` rejects the `access:` presets; use `rules` or `mcp.allow_all_known_mcp_methods: true` instead. Whether `protocol: mcp` changes anything else about how the stock 0.0.116 supervisor treats the endpoint has not been tested, which is why the manual's profile still says `rest`.

> [!NOTE]
> Cost: an untested profile change on the main path. Until it is tested, the main path stays on `rest` and this feature stays here.

### Issue 2: Version skew is unsafe {#issue-2}

**Issue:** inherent to adding a field to a key an older parser splits by count. **Status:** documented in the code; no mitigation beyond "upgrade together".

### Symptoms

None visible. That is the hazard.

### Diagnosis

An older supervisor parses credential keys with a fixed split that folds the new `mcp=` field into the provider tail it ignores. It would then match a tool-qualified key for *any* request to that endpoint and apply a tool-scoped credential to the wrong tool.

### Workaround

Deploy the gateway and the supervisor images together, and recreate every sandbox (a `Sandbox` pins its supervisor image at creation; restarting the pod brings back the stock one). Never run a patched gateway with a stock supervisor.

There is a third, related gap: the profile parser accepts unknown fields. A **stock** CLI accepts a profile with `mcp_method`, lints it clean, imports it, and ignores the selectors. A cluster that looks per-tool-scoped would not be. The patch does not yet add `deny_unknown_fields`; that is the first item on its own to-do list.

## Prerequisites

Only if you intend to continue the work:

* Everything through [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) working on a tenant you can break.
* The fork and branch named in the Version Notes, checked out locally. The diff was uncommitted when work paused; `experimental/per-tool/README.md` says what to do first.
* `podman` to build the three images from the self-contained Containerfiles on the branch (the shipped Dockerfiles only copy prebuilt binaries).

## Installation

Not a procedure, a sketch of how the pieces would be switched in. Each line is an untested change to a tested manifest.

### Step 1: Point the chart at the patched images

In a copy of `manifests/a3-openshell/values-openshell.yaml`: `image.repository`/`image.tag` for the gateway and `supervisor.image.repository`/`supervisor.image.tag` for the supervisor, both set explicitly. The CLI image in `examples/hermes/env.sh` (`OPENSHELL_CLI_IMAGE`) too, because lint and import validate client-side.

### Step 2: A per-tool profile

A copy of `profiles/mcp-token-exchange-profile.yaml.tmpl` with `protocol: mcp` on the endpoint and one `audience_overrides` entry per tool, each with `mcp_method: tools/call`, `mcp_name: <tool>` and `scopes: [tool-<tool>]`. The agent client in Keycloak already carries one `tool-<name>` scope per tool ([Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}})); they would become *optional* scopes requested per exchange instead of default ones.

### Step 3: Recreate the sandbox and prove selection

Recreate the sandbox so it gets the patched supervisor, make one tool call, and read the token the gateway received: it should carry one role. Authorino's decision and the `AGENT-ACTOR` log line show the `jti`, which should now differ per tool.

## Verification

What a proof would look like, none of which has been observed yet:

```text
$ scripts/decode-jwt.sh "<token seen by the gateway for get_pump_status>"
  "resource_access": { "<ns>/telemetry-mcp": { "roles": ["tool:get_pump_status"] } }
  "scope": "roles groups tool-get_pump_status"
```

## Next step

The config-only alternative, one HTTPRoute per *group* of tools so that the URL differs per group, reaches per-group scoping with no OpenShell change at the cost of many more objects per tenant. It is the fallback if the patch is never upstreamed. Either way, the [Reference]({{< relref "agent-security/reference" >}}) section's token lifetimes page lists what the token carries today.
