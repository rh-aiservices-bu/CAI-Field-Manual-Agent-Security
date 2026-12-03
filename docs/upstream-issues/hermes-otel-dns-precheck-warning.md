# hermes_otel: start-up reachability pre-check resolves DNS itself and warns falsely inside a sandbox

**Component:** hermes_otel plugin (fork RHRolun/hermes-otel, commit 3087bc78), running in an OpenShell 0.0.116 sandbox.
**Status:** not yet filed. Cosmetic.

## Summary

At start the plugin logs `mlflow unreachable at <host>:<port> (name does not resolve); exports will be retried and dropped when the queue fills`. Inside an OpenShell sandbox the agent cannot resolve names itself (the proxy resolves on connect), so the pre-check fails while the exporter works: spans arrive.

## Expected

Skip the pre-check, or try an actual connection through the proxy instead of a local lookup.

## Workaround

None needed; ignore the line and confirm delivery at the receiving end.

## Evidence

ttb76, 2026-12-02: warning logged, `POST /v1/traces 200` at the relay, trace present in MLflow. CAI Field Manual for Agent Security, chapter "The Agent's Own Traces", Issue 2.
