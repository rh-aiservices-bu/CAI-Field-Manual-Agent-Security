# Operators and platform on ttb76. 2026-12-02T20:00Z

Not applied here: every object below is a cluster singleton the workshop's GitOps already created on ttb76. This compares the manual's manifests with what is live; the from-zero run happens on a fresh cluster later.

## Operators (manifests/a1-operators)

| Subscription | field | manifest | live |
| --- | --- | --- | --- |
| agent-sandbox-system/agent-sandbox-operator | channel | preview-0.9 | preview-0.9 |
| agent-sandbox-system/agent-sandbox-operator | startingCSV | agent-sandbox-operator.v0.9.0 | agent-sandbox-operator.v0.9.0 |
| agent-sandbox-system/agent-sandbox-operator | installPlanApproval | Manual | Manual |
| kuadrant-system/mcp-gateway | channel | preview | preview |
| kuadrant-system/mcp-gateway | startingCSV | mcp-gateway.v0.7.1 | mcp-gateway.v0.7.1 |
| kuadrant-system/mcp-gateway | installPlanApproval | Manual | Manual |
| kuadrant-system/rhcl-operator | channel | stable | stable |
| kuadrant-system/rhcl-operator | startingCSV | rhcl-operator.v1.4.3 | rhcl-operator.v1.4.3 |
| kuadrant-system/rhcl-operator | installPlanApproval | Manual | Manual |
| redhat-ods-operator/rhods-operator | channel | stable-3.5 | stable-3.5 |
| redhat-ods-operator/rhods-operator | startingCSV | rhods-operator.3.5.0 | rhods-operator.3.5.0 |
| redhat-ods-operator/rhods-operator | installPlanApproval | Manual | Manual |

## Platform (manifests/a2-platform)

### DataScienceCluster components: manifest vs live

| component | manifest | live |
| --- | --- | --- |
| aigateway | Managed | Managed |
| aipipelines | Removed | Removed |
| dashboard | Managed | Managed |
| feastoperator | Removed | Removed |
| kserve | Managed | Managed |
| kueue | Removed | Removed |
| llamastackoperator | Removed | Removed |
| mcplifecycleoperator | Managed | Managed |
| mlflowoperator | Managed | Managed |
| modelregistry | Removed | Removed |
| ogx | Removed | Removed |
| ray | Removed | Removed |
| sparkoperator | Removed | Removed |
| trainer | Removed | Removed |
| trainingoperator | Removed | Removed |
| trustyai | Removed | Managed **differs** |
| workbenches | Removed | Managed **differs** |

The workshop keeps trustyai and workbenches Managed for its own exercises; the manual does not need them.

### Kuadrant

```
[
 {
  "lastTransitionTime": "2026-12-01T06:56:33Z",
  "message": "Kuadrant is ready",
  "reason": "Ready",
  "status": "True",
  "type": "Ready"
 }
]
```

### MLflow

live spec:
```yaml
artifactsDestination: file:///mlflow/artifacts
backendStoreUri: sqlite:////mlflow/mlflow.db
migration:
  mode: Automatic
replicas: 1
serveArtifacts: true
serviceAccountName: mlflow-sa
storage:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 20Gi
workers: 1
```
conditions: MLflowOperatorReady=True, Available=True, Progressing=False, Migration=True

### AdminNetworkPolicy

Live on ttb76: mcp-servers-gateway-only   50. The manual's policy (priority 55, label agent-security/tenant=true) passes a server dry-run:
```
adminnetworkpolicy.policy.networking.k8s.io/agent-security-mcp-servers-gateway-only
```
