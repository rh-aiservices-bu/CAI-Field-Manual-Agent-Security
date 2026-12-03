# Kuadrant: policy module does not load reliably into a running Envoy (RHCL 1.4.3, OpenShift Gateway API)

**Target tracker:** Kuadrant / kuadrant-operator (or Red Hat Connectivity Link support case)
**Status:** draft, not yet filed. Reproduced on the AgentOps workshop clusters (RHCL 1.4.3, OpenShift 4.22, Gateway API Envoy 1.36) and worked around in the CAI Field Manual for Agent Security (`scripts/gateway-rollout.sh`).

## Summary

When an `AuthPolicy` is created or changed on a Gateway whose Envoy is already running, Kuadrant's wasm policy module is fetched at runtime from `kuadrant-system`. We observed two failure modes: (1) the fetch fails with `Retry limit exceeded`; because the module is fail-closed, every request through the gateway answers 503 while both `AuthPolicy` objects report `Enforced=True`; (2) a second in-place load crashes Envoy with `Wasm remote code fetch is unstable and may cause a crash`. An Envoy that starts with the policy already present loads the module cleanly every time.

## Environment

- Red Hat Connectivity Link 1.4.3 (kuadrant-operator, authorino-operator 1.4.3, limitador-operator 1.4.2)
- OpenShift 4.22, Gateway API via `openshift.io/gateway-controller/v1` (Istio-managed Envoy 1.36)
- MCP Gateway operator 0.7.1 extension on the same Gateway (two listeners, `mcp` and `mcps`)

## Steps to reproduce

1. A Gateway with the MCP Gateway extension serving traffic.
2. `oc apply` an `AuthPolicy` targeting a listener of that Gateway (JWT authentication).
3. Wait for `Enforced=True`; send requests through the gateway.

## Expected

Requests are authenticated per the policy once it reports `Enforced`.

## Actual

503 on every request, or an Envoy restart, until the Envoy pod is deleted and recreated. Envoy log excerpts: `Retry limit exceeded` on the wasm fetch; on a later change `Wasm remote code fetch is unstable and may cause a crash`.

## Workaround

Restart the gateway's Envoy after each policy change and probe until it answers the expected status (401 when enforced, 200 when not) three times in a row. Script: https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/scripts/gateway-rollout.sh

## Ask

Either make the in-place wasm load reliable (retry budget, local module source) or document that a Gateway restart is required after AuthPolicy changes on this platform.
