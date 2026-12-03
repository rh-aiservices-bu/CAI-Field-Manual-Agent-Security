---
title: "Cleanup and Teardown"
description: "Remove the tenant without leaving finalizers behind, then the cluster-scoped pieces."
weight: 100
---

Remove the tenant without leaving finalizers behind, then the cluster-scoped pieces.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Order matters when taking this apart, for three reasons. Some objects refuse to go while others depend on them (a provider while a sandbox uses it). Some objects carry *finalizers*, a note that says "a controller must clean up before this is deleted", and if that controller is already gone the object hangs forever (the MCP Gateway's registrations and extension). And one object, the realm import, may or may not take the realm with it. So: the things inside the box first, then the box, then the doors, then the room.

> [!WARNING]
> **Not yet executed.** This order was written from the dependencies the chapters created and from the workshop this manual was distilled from. It will be run against the test tenant when the manual is finished, and this note replaced with what happened, including whether deleting the `KeycloakRealmImport` deletes the realm.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Validation status | **not yet executed**; to be validated when the test tenant on ttb76 is torn down | See the warning above. |

## Prerequisites

* `source scripts/env.sh` and `source examples/hermes/env.sh` in the shell you tear down from, so every name below resolves to the tenant you mean.
* `source scripts/openshell-via-pod.sh` if you use the Pod variant: the `openshell` commands below run before the CLI pod is removed.
* `KC_REALM_ADMIN_PASSWORD` exported, for the realm.

## Installation

Here, removal. Each step names what it removes and why it comes where it does.

### Step 1: The sandbox, and what it was bound to

Providers cannot be deleted while a sandbox has them attached, so the sandbox goes first.

```sh
openshell sandbox delete "$SANDBOX_NAME"
openshell provider delete "$MCP_PROVIDER"
openshell provider delete "$MODEL_PROVIDER"
openshell provider profile delete mcp-token-exchange
openshell provider profile delete model-endpoint
```

### Step 2: The keepers and the provenance pipeline

These talk to the gateway and Keycloak; remove them before either goes.

```sh
oc delete deploy,cm,netpol -n "$NS" -l app.kubernetes.io/name=role-watch
oc delete deploy,cm,netpol -n "$NS" -l app.kubernetes.io/name=operator-token-restamp
oc delete deploy/operator-token-restamp deploy/role-watch cm/operator-token-restamp cm/role-watch -n "$NS" --ignore-not-found
oc delete netpol openshell-gateway-ingress-from-restamp openshell-gateway-ingress-from-role-watch -n "$NS" --ignore-not-found
oc delete deploy,svc,sa,role,rolebinding -n "$NS" -l app.kubernetes.io/name=mcp-provenance-collector
oc delete deploy/mcp-provenance-collector svc/mcp-provenance-collector sa/mcp-provenance-collector cm/mcp-provenance-collector-config -n "$NS" --ignore-not-found
oc delete role,rolebinding mcp-provenance-collector-mlflow -n "$NS" --ignore-not-found
oc delete envoyfilter mcp-provenance-accesslog -n "$NS" --ignore-not-found
oc delete secret operator-credentials realm-admin-credentials -n "$NS" --ignore-not-found
```

### Step 3: Policies, then the gateway's objects, in dependency order

The `MCPServerRegistration` and `MCPGatewayExtension` objects carry the `mcp.kuadrant.io/finalizer`; their controller must be able to reach the broker to release them, which is why they go before the Gateway and before the namespace's network policies.

```sh
oc delete authpolicy mcp-auth-policy mcp-authz-policy -n "$NS" --ignore-not-found
for s in $MCP_SERVERS; do oc delete mcpserverregistration "$s" -n "$NS" --ignore-not-found; done
oc wait --for=delete mcpserverregistration --all -n "$NS" --timeout=120s
oc delete httproute -n "$NS" -l mcp-server=true
oc delete mcpgatewayextension "$GATEWAY_NAME" -n "$NS" --ignore-not-found
oc wait --for=delete mcpgatewayextension/"$GATEWAY_NAME" -n "$NS" --timeout=120s
oc delete gateway "$GATEWAY_NAME" -n "$NS" --ignore-not-found
oc delete cm "${GATEWAY_NAME}-parameters" netpol mcp-broker-from-controller -n "$NS" --ignore-not-found
```

If a registration or the extension stays `Terminating`, the controller could not reach the broker (its NetworkPolicy was removed too early, or the controller is down). Fix the reach first; removing the finalizer by hand is the last resort and leaves state behind in the controller.

### Step 4: The relays, the console, the servers and the plant

```sh
oc delete deploy,svc,cm -n "$NS" -l app.kubernetes.io/name=agent-relay
oc delete deploy/agent-relay svc/agent-relay cm/agent-relay netpol/openshell-gateway-ingress-from-relay -n "$NS" --ignore-not-found
oc delete deploy,svc,route,sa -n "$NS" -l app.kubernetes.io/name=water-plant-ui
oc delete deploy/mlflow-relay svc/mlflow-relay cm/mlflow-relay cm/mlflow-service-ca -n "$NS" --ignore-not-found
oc delete sa/agent-tracing role/agent-tracing-mlflow rolebinding/agent-tracing-mlflow -n "$NS" --ignore-not-found
for s in $MCP_SERVERS; do oc delete mcpserver "$s" -n "$NS" --ignore-not-found; done
oc delete deploy/plant-api svc/plant-api -n "$NS" --ignore-not-found
oc delete netpol allow-ingress-within-namespace -n "$NS" --ignore-not-found
```

The MLflow experiment and its traces stay in MLflow; delete them in the MLflow UI if you want them gone.

### Step 5: The OpenShell gateway

```sh
oc delete deploy/openshell-cli -n "$NS" --ignore-not-found
helm uninstall "$OPENSHELL_RELEASE" -n "$NS"
oc delete netpol openshell-gateway-ingress openshell-sandbox-ingress -n "$NS" --ignore-not-found
oc delete rolebinding "${OPENSHELL_RELEASE}-sandbox-privileged-scc" -n "$NS" --ignore-not-found
oc get clusterrole,clusterrolebinding | grep "$OPENSHELL_RELEASE"
```

The last line should print nothing: the chart derives cluster-scoped names from the release and Helm removes them. If anything is left, delete it by name.

### Step 6: The realm

```sh
oc delete keycloakrealmimport "$REALM" -n "$KC_NAMESPACE"
curl -sk "https://${KC_HOST}/realms/${REALM}/.well-known/openid-configuration" -o /dev/null -w '%{http_code}\n'
```

If that prints `200`, the realm is still there: the import object was only the instruction to create it. Delete the realm through the admin API, authenticating as the realm's own admin (the master realm's admin also works):

```sh
TOKEN=$(curl -sk -X POST "https://${KC_HOST}/realms/${REALM}/protocol/openid-connect/token" \
  -d grant_type=password -d client_id=admin-cli -d username=admin --data-urlencode "password=${KC_REALM_ADMIN_PASSWORD}" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["access_token"])')
curl -sk -X DELETE -H "Authorization: Bearer $TOKEN" "https://${KC_HOST}/admin/realms/${REALM}" -o /dev/null -w '%{http_code}\n'   # 204
```

Whether the first step is enough, or the second is needed, is exactly what the pending teardown will record here.

### Step 7: The namespace, and the one cluster-scoped object the tenant owns

```sh
oc delete namespace "$NS"
oc delete adminnetworkpolicy agent-security-mcp-servers-gateway-only
```

The ANP selects every namespace labelled `agent-security/tenant=true`; delete it only when the last such tenant is gone.

### Step 8: Cluster scope, only if nothing else uses it

Each in its own chapter's order reversed, and only on a cluster that was set up solely for this manual:

```sh
# SPIRE: the five CRs in reverse, then the operator
for k in spireoidcdiscoveryprovider spiffecsidriver spireagent spireserver zerotrustworkloadidentitymanager; do oc delete $k cluster; done
oc delete -k manifests/c1-spire/operator
# Keycloak: instance, then operator (the PVC keeps the database until you delete it)
oc delete keycloak keycloak -n keycloak; oc delete -f manifests/b1-keycloak/instance/postgresql.yaml; oc delete -k manifests/b1-keycloak/operator
# Platform and operators: MLflow and Kuadrant CRs, the DSC, then the Subscriptions
oc delete -k manifests/a2-platform/mlflow; oc delete -k manifests/a2-platform/kuadrant; oc delete -k manifests/a2-platform/rhoai
oc delete -k manifests/a1-operators
```

Deleting a Subscription does not delete its CSV or its CRDs; `oc delete csv <name> -n <ns>` and `oc get crd | grep <group>` finish the job. RHOAI's uninstall has its own documented procedure; follow that rather than deleting CRDs by hand.

## Verification

```sh
oc get all,netpol,authpolicy,mcpserverregistration,mcpgatewayextension -n "$NS" 2>&1 | head
oc get namespace "$NS" 2>&1
oc get clusterrole,clusterrolebinding | grep -c "$OPENSHELL_RELEASE"
curl -sk "https://${KC_HOST}/realms/${REALM}/.well-known/openid-configuration" -o /dev/null -w '%{http_code}\n'
```

Expected output: `No resources found`, `NotFound` for the namespace, `0`, and `404` from Keycloak.

## Next step

Nothing: that was the last page. To start again, [Before You Start]({{< relref "agent-security/before-you-start" >}}).
