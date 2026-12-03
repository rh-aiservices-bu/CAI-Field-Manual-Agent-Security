# Platform for the sandbox section

| Directory | Creates | Needs |
| --- | --- | --- |
| `rhoai/` | `DataScienceCluster/default-dsc` (kserve, aigateway, mcplifecycleoperator, mlflowoperator, dashboard) | RHOAI operator CSV Succeeded |
| `kuadrant/` | `Kuadrant/kuadrant` in `kuadrant-system` (Authorino + Limitador instances) | RHCL operator CSV Succeeded; run `scripts/kuadrant-restart-if-stuck.sh` afterwards |
| `mlflow/` | cluster-scoped `MLflow/mlflow`, deployed into `redhat-ods-applications` | the DSC's `mlflowoperator` Ready |
| `network/` | `AdminNetworkPolicy/agent-security-mcp-servers-gateway-only` at priority 55 | nothing; tenant namespaces must carry `agent-security/tenant: "true"` |

Nothing in here is tenant-specific, so there are no templates. The ANP selects by label, not by namespace name.
