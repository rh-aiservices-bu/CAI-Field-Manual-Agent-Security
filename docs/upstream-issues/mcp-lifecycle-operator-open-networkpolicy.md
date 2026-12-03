# MCP lifecycle operator: the generated NetworkPolicy allows ingress from every source

**Component:** Red Hat OpenShift AI 3.5.0, `mcplifecycleoperator` component (`MCPServer` CRD `mcp.x-k8s.io/v1alpha1`).
**Status:** not yet filed.

## Summary

For every `MCPServer` the operator creates a NetworkPolicy that allows ingress on the server port with no `from` selector. NetworkPolicies are additive, so no other NetworkPolicy in the namespace can narrow it, and the operator recreates its policy when deleted. Any pod on the cluster can call the MCP server directly, around whatever gateway and authorization sit in front of it.

## Steps to reproduce

1. Create an `MCPServer` with `config.port: 8080`.
2. From any pod (same or another namespace), POST an MCP `initialize` to `http://<server>.<ns>.svc:8080/mcp`.

## Expected

A way to restrict ingress, for example an option on the CR to set the policy's `from`, or to not create one.

## Actual

HTTP 200 from anywhere. Reproduced on ttb76, 2026-12-02: `direct telemetry-mcp:8080 -> HTTP 200` before the workaround.

## Workaround

An `AdminNetworkPolicy` (evaluated before NetworkPolicies, Deny wins) that allows the Gateway's Envoy pods and the MCP Gateway broker and denies every other source. `manifests/a2-platform/network/adminnetworkpolicy.yaml` in the CAI Field Manual for Agent Security; after it the same call times out while the gateway path keeps answering.

## Evidence

Chapter "Tools Through One Door", Step 5, and capture `docs/validation/ttb76/05-tools-through-the-gateway.md`.
