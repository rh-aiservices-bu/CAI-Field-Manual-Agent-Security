# MCP Gateway operator: the RHCL dependency is resolved into the dependent's namespace

**Component:** MCP Gateway operator 0.7.1 (`mcp-gateway`, channel `preview`), OLM on OpenShift 4.22.
**Status:** not yet filed. Draft for the owner to file against the MCP Gateway operator (or its OLM bundle).

## Summary

The `mcp-gateway` bundle declares a package dependency on `rhcl-operator`. When the Subscription is created in a namespace other than the one RHCL is installed in, OLM satisfies the dependency by installing a second RHCL (and Authorino) in that namespace, and one of the two Authorino operators fails with `InterOperatorGroupOwnerConflict`.

## Steps to reproduce

1. Install `rhcl-operator` 1.4.3 in `kuadrant-system` (AllNamespaces OperatorGroup).
2. Create a Subscription for `mcp-gateway` in a different namespace, for example `mcp-gateway-system`, with its own OperatorGroup.
3. Approve the InstallPlans.

## Expected

The dependency is satisfied by the RHCL already installed cluster-wide.

## Actual

A second `rhcl-operator` CSV and its dependencies appear in the new namespace; `authorino-operator` in one namespace reports `InterOperatorGroupOwnerConflict`.

## Workaround

Create the `mcp-gateway` Subscription in the same namespace as `rhcl-operator` (`kuadrant-system`). Documented in the CAI Field Manual for Agent Security, chapter "Operators", Issue 1.

## Evidence

Observed on the workshop clusters this manual grew out of; the manual's `manifests/a1-operators/rhcl-mcp-gateway/` carries the workaround and matched the live cluster ttb76 on 2026-12-02.
