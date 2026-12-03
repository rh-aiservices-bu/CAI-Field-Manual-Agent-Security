# Operators for the sandbox section

| Directory | Namespace | Subscriptions | Why here |
| --- | --- | --- | --- |
| `agent-sandbox/` | `agent-sandbox-system` | `agent-sandbox-operator` (preview-0.9, v0.9.0) | the `Sandbox` CRD OpenShell's Kubernetes driver creates pods through |
| `rhoai/` | `redhat-ods-operator` | `rhods-operator` (stable-3.5, 3.5.0) | the DataScienceCluster: Gateway API class, MCP server lifecycle, MLflow |
| `rhcl-mcp-gateway/` | `kuadrant-system` | `rhcl-operator` (stable, v1.4.3) and `mcp-gateway` (preview, v0.7.1) | AuthPolicy/Authorino and the MCP Gateway broker. **Same namespace on purpose** - see the comment in `rhcl-mcp-gateway/operatorgroup.yaml`'s directory and the chapter |

Every Subscription pins `startingCSV` and uses `installPlanApproval: Manual`, so nothing upgrades on its own. Approve the generated InstallPlans with:

```sh
scripts/approve-installplans.sh manifests/a1-operators/pins.txt
```

Versions were verified against the `redhat-operators` catalog on OpenShift 4.22. A catalog refresh can retire a pinned CSV; the symptom is a Subscription stuck without an InstallPlan.
