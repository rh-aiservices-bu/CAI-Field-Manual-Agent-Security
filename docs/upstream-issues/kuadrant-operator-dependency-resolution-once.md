# Kuadrant operator: dependency presence is checked only at start-up

**Component:** Red Hat Connectivity Link 1.4.3 (Kuadrant operator), OLM-installed with Authorino 1.4.3 and Limitador 1.4.2 from one InstallPlan.
**Status:** not yet filed.

## Summary

The Kuadrant operator checks whether the Authorino and Limitador operators are installed once, when its pod starts, and caches the result. Because OLM installs all three from one InstallPlan, their pods start within seconds of each other and Kuadrant sometimes looks before Authorino is up. From then on every AuthPolicy in every namespace is rejected with `Accepted=False reason=MissingDependency` until the Kuadrant pod is restarted.

A sibling race: the operator loses CRD discovery at start (`cannot find RESTMapping for APIVersion kuadrant.io/v1beta1 Kind Kuadrant` in its log), never creates its Authorino and Limitador CRs, and reports `LimitadorNotReady` instead.

## Steps to reproduce

1. Subscribe to `rhcl-operator` with Manual approval and approve the InstallPlan (which carries rhcl, authorino, limitador, dns).
2. Create `Kuadrant/kuadrant`.
3. Create an AuthPolicy.

Intermittent; observed on several fresh clusters.

## Expected

The operator re-checks dependencies, or watches for them, once they are installed.

## Actual

`Accepted=False` on every AuthPolicy for the life of the pod. The condition's own message says to restart the pod.

## Workaround

Delete the Kuadrant operator pod after `deploy/authorino-operator` is Available. `oc rollout restart` does not work: the Deployment is owned by the CSV and OLM reverts the restartedAt annotation. The manual ships `scripts/kuadrant-restart-if-stuck.sh`, which restarts only when the dependency is actually up and the condition or the missing CRs say so.

## Evidence

Timings from the workshop clusters: Kuadrant pod started 15:16:09Z, stamped MissingDependency at 15:16:35Z, authorino-operator Available at 15:16:38Z. Documented in the CAI Field Manual for Agent Security, chapter "Platform", Issue 1.
