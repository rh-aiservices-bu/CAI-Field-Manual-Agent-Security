# Kuadrant on OpenShift Gateway API: Envoy's default startup probe is too short with the policy module loaded

**Component:** Red Hat Connectivity Link 1.4.3 (Kuadrant wasm-shim), OpenShift gateway controller Envoy 1.36.
**Status:** not yet filed.

## Summary

Once an AuthPolicy targets the Gateway, Envoy compiles Kuadrant's wasm policy module (about 5 MB) before it reports ready. At the Gateway class default of 500m CPU this took about 28 s; Istio's default startup probe allows about 30 s (30 x 1 s), so the pod was killed just before ready, repeatedly.

## Workaround

Through the Gateway's `infrastructure.parametersRef` ConfigMap: `startupProbe.failureThreshold: 180` on `istio-proxy` and a 1 CPU limit.

## Evidence

Observed on the workshop clusters; `manifests/a5-tools/gateway/parameters.yaml.tmpl`. CAI Field Manual for Agent Security, chapter "Tools Through One Door", Issue 3.
