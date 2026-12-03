# OpenShell Helm chart: the Agent Sandbox preflight fails every client-side render

**Component:** OpenShell Helm chart 0.0.116 (`oci://ghcr.io/nvidia/openshell/helm-chart`).
**Status:** not yet filed.

## Summary

The chart's `agentSandbox.preflight` (new in 0.0.116) checks `.Capabilities.APIVersions` for `agents.x-k8s.io/v1beta1` or `v1alpha1` and fails the render otherwise. `helm template` and GitOps tools that render client-side have no cluster to ask, so the render fails even when the CRDs are installed:

```
Agent Sandbox is required but neither agents.x-k8s.io/v1beta1 nor v1alpha1 is served by this cluster
```

## Steps to reproduce

`helm template x oci://ghcr.io/nvidia/openshell/helm-chart --version 0.0.116` on a machine with the Agent Sandbox CRDs present on the target cluster.

## Expected

The preflight is skipped, or downgraded to a warning, when `.Capabilities.APIVersions` is not populated from a live cluster.

## Workaround

`agentSandbox.preflight.enabled: false`. `openshell sandbox create` still fails clearly if the operator is really missing.

## Evidence

CAI Field Manual for Agent Security, chapter "The OpenShell Gateway", Issue 1; the manual's `manifests/a3-openshell/values-openshell.yaml`.
