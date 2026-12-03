---
title: "Newer OpenShell (0.1.x) - Untested Notes"
description: "What changed after 0.0.116 that affects this manual, read from the upstream repository and listed as notes, not as verified steps."
weight: 65
---

What changed after 0.0.116 that affects this manual, read from the upstream repository and listed as notes, not as verified steps.

> [!WARNING]
> **UNTESTED.** Nothing on this page has been run. Every statement below comes from reading the upstream repository at tag `v0.1.11-pre.3` and diffing it against `v0.0.116`, the version this manual was validated with. Treat each note as a pointer to check, not as an instruction.

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

This manual was validated on OpenShell 0.0.116, and the vendored chart under `charts/vendor/` is that version. Upstream has since released the 0.1.x line, which moved the chart to a new registry, restructured the Helm values, changed what a sandbox pod needs from OpenShift, and added a gateway-mediated way to obtain sandbox identities. Some of that would simplify this manual; some of it would change the identity chapters. This page lists what we found so that whoever re-validates on 0.1.x knows where to look. The tracked task is in `docs/backlog.md`.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShell, validated | 0.0.116 | Vendored chart `charts/vendor/helm-chart-0.0.116.tgz`, CLI 0.0.116. |
| OpenShell, read about | 0.1.11-pre.3 | Upstream repository, `docs/` and `deploy/helm/openshell/`. |
| Validation status | **UNTESTED** | Documentation reading only. |

## What moved, and what it would change here

### The chart and the images

| | 0.0.116 (this manual) | 0.1.x (read, untested) |
| --- | --- | --- |
| Chart | `oci://ghcr.io/nvidia/openshell/helm-chart`, vendored | `oci://quay.io/ai-openshell/charts/openshell --version <v>` |
| Gateway image values | `image.repository`, `image.tag` | `gateway.image.registry/repository/tag/digest` (default `quay.io/ai-openshell/gateway:latest`) |
| Supervisor and sandbox runtime | `supervisor.image.*`, `server.sandboxImage` | `sandboxRuntime.*`, `sandbox.*` |
| Gateway configuration | individual `server.*` values rendered into `gateway.toml` | a `gatewayConfig` map (`version: 2`) rendered into the mounted `gateway.toml`; `server.*` still exists and `gatewayConfig` fields take precedence. There is a migration page, `docs/kubernetes/migrate-gateway-config.mdx`. |
| Upgrading | | "Running sandboxes keep their supervisor and sandbox runtime images until they stop", so an upgrade does not change a live sandbox. Same as what this manual observed for `--provider` bindings: recreate, do not restart. |

What this would change in the manual: `manifests/a3-openshell/values-openshell.yaml` and `manifests/c2-identity/values-openshell-spiffe.yaml` would need rewriting against the new keys; the `agentSandbox.preflight`, `podSecurityContext.fsGroup: null` and `securityContext.runAsUser: null` workarounds need re-checking (see the next point); `OPENSHELL_VERSION` in `scripts/env.sh` and the CLI image must move together.

### OpenShift: no privileged SCC

0.1.x's OpenShift page says the Kubernetes driver "resolves the UID range assigned to each OpenShift namespace and renders the sandbox and supervisor with a numeric non-root identity from that range", and that OpenShell "does not require the `privileged` SCC or any added Linux capability": each container runs with `allowPrivilegeEscalation: false`, all capabilities dropped and `RuntimeDefault` seccomp. It warns that the runtime profile must allow an unprivileged process to install a nested seccomp user-notification filter and to use Landlock, and that sandbox start-up fails if either probe fails.

What this would change: `manifests/a3-openshell/scc-rolebinding.yaml.tmpl` (the `privileged` SCC on the sandbox ServiceAccount) should become unnecessary. This is the single most valuable thing to verify, because it removes the one object in this manual that a security review flags first.

### OpenShift version floor

"OpenShell requires OpenShift 4.19 or later. The RHCOS kernels in OpenShift 4.16 through 4.18 (RHEL 9.4, 5.14.0-427) are built without Landlock." This manual's own floor is already 4.19 for the MCP Gateway operator, so nothing changes, but the reason is now documented upstream.

### NetworkPolicy enforcement is a stated requirement

The 0.1.x docs require a CNI that enforces ingress and egress `NetworkPolicy` in sandbox namespaces: "OpenShell creates the policies, but Kubernetes does not verify that the CNI applies them." OVN-Kubernetes on OpenShift does. The manual's own policies (`manifests/a3-openshell/networkpolicies.yaml.tmpl`) would sit beside OpenShell's.

### Managed workspace namespaces

0.1.x can create one namespace per *workspace* and, on OpenShift, waits for the cluster to allocate the namespace's UID range and MCS labels before provisioning. This manual uses one namespace per tenant and the `default` workspace; the new mode is an alternative, not a requirement.

### `spiffe_broker`: gateway-owned sandbox SVIDs

The 0.1.x values carry a new `openshell.gateway.spiffe_broker` section: "enables gateway-owned sandbox JWT-SVID acquisition over mTLS. Configure node_local_port or endpoint, an exact or cluster-scoped peer identity, the Workload API socket, and the stable sandbox SPIFFE ID prefix. SPIRE must authorize the gateway and attest its Sandbox references." The `server.providerTokenGrants.spiffe` block this manual uses is still present with the same comment.

What this might change: the [attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) chapter has the *sandbox* fetch its own JWT-SVID through a mounted Workload API socket. With `spiffe_broker`, the gateway would obtain the sandbox's SVID on its behalf. The agent client's id in Keycloak (the sandbox's SPIFFE ID) and the `azp` predicate might change shape ("stable sandbox SPIFFE ID prefix" suggests they would). Do not assume the realm delta carries over unchanged.

### End-to-end TLS through the Gateway API

0.1.x documents `BackendTLSPolicy` on OpenShift 4.22+ for re-encrypting from the OpenShift router to the gateway pod. This manual never exposes the OpenShell gateway outside the cluster (the CLI runs in a pod, or through a port-forward), so this is optional.

### Topology page removed, HA and workspaces added

`docs/kubernetes/topology.mdx` is gone; `high-availability.mdx` and `workspaces.mdx` are new. Neither affects a single-replica tenant gateway.

## What would NOT change

* The sandbox model: supervisor as the first process, static policy at creation, dynamic network rules, placeholders, token grants with a per-request exchange. The `providerTokenGrants.spiffe` values comment is unchanged between the two versions.
* The MCP Gateway, Keycloak and SPIRE chapters: none of them depends on an OpenShell version except through the SPIFFE IDs above.

## How to re-validate

1. Pull the 0.1.x chart, `helm show values`, and map every key in `manifests/a3-openshell/values-openshell.yaml` and `manifests/c2-identity/values-openshell-spiffe.yaml` to its new name.
2. Install into a fresh tenant namespace **without** `scc-rolebinding.yaml.tmpl` and create a sandbox. If it starts, drop the SCC binding from the manual.
3. Re-run the [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) chapter; check `openshell policy get --full` has the same sections.
4. Re-run [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) with the socket-mount approach first; then evaluate `spiffe_broker` as a separate experiment.
5. Record the result in the [changelog]({{< relref "agent-security/changelog" >}}) and remove the UNTESTED markers here only for what was run.
