# MCP Gateway operator: `MCPGatewayExtension.spec.targetRef.namespace` default is not applied

**Component:** MCP Gateway operator 0.7.1.
**Status:** not yet filed.

## Summary

The CRD documents `targetRef.namespace` as optional, defaulting to the extension's own namespace. The controller looks the Gateway up in namespace `""` when the field is omitted and rejects the extension with `invalid: gateway target /mcp-gateway not found`; every `MCPServerRegistration` then reports `no valid mcpgatewayextensions configured`.

## Steps to reproduce

Create an `MCPGatewayExtension` whose `targetRef` names an existing Gateway in the same namespace without `namespace:`.

## Expected

The documented default.

## Workaround

Set `spec.targetRef.namespace` explicitly.

## Evidence

Observed on the workshop clusters this manual grew out of; `manifests/a5-tools/gateway/extension.yaml.tmpl` sets the field. CAI Field Manual for Agent Security, chapter "Tools Through One Door", Issue 1.
