# OpenShell: the sandbox egress proxy trusts public roots only; no way to add a CA

**Component:** OpenShell 0.0.116 (supervisor egress proxy, `protocol: rest` endpoints).
**Status:** not yet filed.

## Summary

For a `protocol: rest` network rule the supervisor terminates and re-originates TLS and verifies the upstream against a built-in trust store of public roots. A destination with a certificate from a private CA, here MLflow with a certificate from OpenShift's service CA, is allowed by policy and then fails the handshake:

```
NET:OPEN ALLOWED [policy:mlflow_tracing] ... NET:FAIL
```

Neither the Helm chart nor the gateway exposes a setting for additional CAs.

## Expected

A chart value or policy field for extra trusted CA certificates, or honouring a mounted CA bundle.

## Workaround

A plain-HTTP relay in the namespace (nginx) that forwards over HTTPS and verifies the private CA itself; the sandbox policy names the relay. `manifests/a6-tracing/mlflow-relay.yaml.tmpl`.

## Evidence

Observed on the workshop clusters this manual grew out of; relay path verified on ttb76 2026-12-02 (`docs/validation/ttb76/06-trace-the-agent.md`). CAI Field Manual for Agent Security, chapter "The Agent's Own Traces", Issue 1.
