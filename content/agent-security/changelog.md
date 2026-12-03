---
title: "Guide Changelog"
description: "What changed in this manual, by month, with pull requests."
weight: 110
---

What changed in this manual, by month, with pull requests.

## What this is, in plain words

A record of changes to the manual itself, not to the software it describes. Each entry says what was added, what was validated and on which cluster, and what is still pending, so a reader can judge how fresh a chapter is.

## 2026-12 - initial version

**Added.** The whole manual: two sections (Sandbox the agent; Give the agent an identity), the appendices, the reference, the experimental chapter, the demos. Manifests under `manifests/`, scripts under `scripts/`, the Hermes example under `examples/hermes/`, the vendored OpenShell chart 0.0.116 under `charts/vendor/`.

**Validated** on one test cluster (OpenShift 4.22.22, RHOAI 3.5.0, RHCL 1.4.3, MCP Gateway 0.7.1, RHBK 26.4.18, ZTWIM 1.1.3, OpenShell 0.0.116) with tenant `agentsec` on 2026-12-02; raw captures in `docs/validation/ttb76/`:

* The OpenShell gateway, the sandbox, the three policy doors, tools through the open gateway, the AdminNetworkPolicy closing the side door, traces through the relay, the console through the agent relay.
* The realm, the two AuthPolicies: 401 without a token, 200 with one, 403 after a revoke, through a raw client and through the agent.
* A test pod's JWT-SVID, the realm identity delta, the gateway and sandbox with the Workload API mounted, the two-stage exchange, the four intersection cases, the role watch, the re-stamp keeper.
* The actor chain in the access log and the gateway's span nested under the agent's tool span in MLflow.

**Not yet validated** (see `docs/backlog.md`):

* The from-zero install of the operators, the platform singletons, Keycloak's instance and SPIRE's instance: on the test cluster they pre-existed and were compared with the manifests instead.
* `scripts/install.sh` and `scripts/verify.sh` as a whole.
* The Workstation CLI variant.
* The cleanup chapter's order, and whether deleting a `KeycloakRealmImport` deletes the realm.
* Everything on the [Newer OpenShell]({{< relref "agent-security/openshell-newer" >}}) page.
* The supervisor half of [per-tool token minting]({{< relref "agent-security/experimental/per-tool-tokens" >}}).

**Known gaps carried as TODO.** The example images are published from a personal registry (`quay.io/rlundber/...`) and need to move; the upstream issues referenced as "not yet filed" have drafts under `docs/upstream-issues/` awaiting filing.

Pull requests: none yet; the first commit is this version.
