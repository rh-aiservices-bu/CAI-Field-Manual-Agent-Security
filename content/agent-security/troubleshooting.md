---
title: "Field Notes: Troubleshooting and Triage"
description: "Where to look first, the issues that cut across chapters, and every tracker referenced in this manual."
weight: 75
---

Where to look first, the issues that cut across chapters, and every tracker referenced in this manual.

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Most known issues live on the page where you meet them, in an `Issue N` block with symptoms, diagnosis and workaround. This page is for the moment when you do not yet know which page you are on: a tool call "does not work" and nothing says why. It gives an order in which to look, because this stack has five places that each record a decision, and reading them in the right order turns "does not work" into one sentence. It then collects the issues that show up in more than one chapter, and the list of trackers.

## Triage order

A tool call passes five checkpoints. Each one writes something down. Read them in this order and stop at the first one that says no.

| # | Checkpoint | Where it writes | What a "no" looks like | Read it with |
| --- | --- | --- | --- | --- |
| 1 | The sandbox's supervisor: may this process reach this host? | the OCSF audit log | `NET:OPEN [MED] DENIED <binary> -> <host>:<port> [policy:- ...]` | `openshell logs <sandbox> --since 5m --source sandbox \| grep DENIED` |
| 2 | The supervisor's proxy: is a credential placed? | nothing on success; a failed token grant answers the agent with 502 | the agent sees `502` on `/mcp`; the gateway log shows a `ExchangeProviderSubjectToken` with an error | `oc logs <openshell-release>-0 -n <ns> \| grep -i exchange` |
| 3 | The MCP Gateway, public listener: is there a valid token? | Authorino's decision log | `"authorized":false` on the request to the gateway's Service host, status 401 at Envoy | `oc logs -n kuadrant-system deploy/authorino \| grep '"outgoing authorization response"'` |
| 4 | The MCP Gateway, internal listener: does the token carry the role, and is the caller the agent? | Authorino, and the `AGENT-ACTOR` access-log line on the `mcps` hop | `PERMISSION_DENIED`, status 403 with authority `<server>.mcp.local` | the same Authorino command; `oc logs -n <ns> -l gateway.networking.k8s.io/gateway-name=mcp-gateway \| grep AGENT-ACTOR` |
| 5 | The MCP server itself | its pod log | a tool error inside a `200` (`isError: true`) | `oc logs deploy/<server> -n <ns>` |

Two things to know before reading any of them:

* **The agent's sentence is not evidence.** After a refused tool call the model sometimes invents a value instead of saying it was refused, and after an identical question it may answer from the previous conversation without calling a tool at all (its API derives a session from the first message). Only Authorino's decision and the gateway's status code say what happened.
* **Every tool call crosses the gateway twice.** Hop 1 is the public `mcp` listener (authority: the gateway's Service name), hop 2 the internal `mcps` listener (authority `<server>.mcp.local`). Only hop 2 carries the tool name and the actor. Protocol traffic (`initialize`, `tools/list`) never makes hop 2.

## Issues that cut across chapters

### Issue 1: A policy change looks applied and is not {#issue-1}

**Issue:** Kuadrant's policy module is loaded into a *running* Envoy; see the gate chapter's issue block ([Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}#issue-1)). **Status:** workaround in `scripts/gateway-rollout.sh`.

### Symptoms

An `AuthPolicy` reports `Accepted=True, Enforced=True` and the gateway still answers 200 to an unauthenticated request, or answers 503 to everything, or Envoy restarts in a loop.

### Diagnosis

```sh
oc get authpolicy -n $NS -o custom-columns=NAME:.metadata.name,ACCEPTED:.status.conditions[?\(@.type==\"Accepted\"\)].status,ENFORCED:.status.conditions[?\(@.type==\"Enforced\"\)].status
oc get envoyfilter -n $NS
scripts/mcp-call.sh status     # expect 401 with a policy, 200 without
```

### Workaround

`scripts/gateway-rollout.sh` after every policy change. It waits for Enforced, restarts the Envoy pod so the module loads at start-up, and probes until the expected code settles three times. The agent's MCP session does not survive it; restart the agent.

> [!NOTE]
> Cost: ten to forty seconds of gateway unavailability per policy change, and an agent restart.

### Issue 2: A revoked role still works for a while {#issue-2}

**Issue:** by design on both sides: the gateway reads roles from the token it is handed, and OpenShell caches the exchanged token for `cache_ttl_seconds` (300). **Status:** workaround in the keepers.

### Symptoms

A role revoked in Keycloak keeps working for up to five minutes (attested path) or until the agent's token is refreshed (password-grant path).

### Diagnosis

Compare the time of the revoke with the `iat` of the token the gateway last accepted: `scripts/kc-tool-role.sh list` for the current roles, Authorino's log for the decision time.

### Workaround

The [re-stamp keeper]({{< relref "agent-security/agent-identity/attested-identity" >}}) renews the stored operator token on a timer, and `provider update` drops the cache; the [role watch]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) does the same the moment a role changes and restarts the agent. Measured on the test cluster: a revoke landed on the next call within eight seconds.

> [!NOTE]
> Cost: two small Deployments that hold the operator and realm-admin passwords in Secrets.

### Issue 3: The Kuadrant operator refuses every policy forever {#issue-3}

**Issue:** `kuadrant-operator-dependency-resolution-once`, not yet filed; reproduced live and documented in the [Platform]({{< relref "agent-security/sandbox/platform" >}}#issue-1) chapter. **Status:** workaround in `scripts/kuadrant-restart-if-stuck.sh`.

### Symptoms

Every `AuthPolicy` in every namespace: `Accepted=False reason=MissingDependency`, or `LimitadorNotReady`, with no Authorino instance ever created.

### Diagnosis

```sh
oc get kuadrant kuadrant -n kuadrant-system -o jsonpath='{.status.conditions[?(@.type=="Ready")]}'
oc get authorinos.operator.authorino.kuadrant.io,limitadors.limitador.kuadrant.io -n kuadrant-system
```

### Workaround

Delete the Kuadrant operator pod (not `rollout restart`, which OLM reverts): `scripts/kuadrant-restart-if-stuck.sh`.

### Issue 4: The sandbox proxy cannot verify an in-cluster certificate {#issue-4}

**Issue:** `openshell-egress-proxy-custom-ca`, not yet filed; documented in [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}#issue-1). **Status:** workaround: a relay.

### Symptoms

The audit log shows `NET:OPEN ALLOWED [policy:...]` immediately followed by `NET:FAIL` for an HTTPS host whose certificate is signed by OpenShift's service CA; the agent's exporter reports export failures.

### Workaround

A plain-HTTP relay in the namespace that re-encrypts with the service CA (`manifests/a6-tracing/mlflow-relay.yaml.tmpl`). The sandbox rule names the relay.

### Issue 5: `oc cp` into an existing directory nests it {#issue-5}

**Issue:** `kubectl cp` semantics, not a bug. **Status:** handled in `scripts/openshell-via-pod.sh`.

### Symptoms

After a second upload the sandbox still runs the old configuration; `/work/<dir>/<dir>` exists in the CLI pod.

### Workaround

The Pod wrapper removes the previous copy before copying. If you copy by hand, `oc exec ... -- rm -rf /work/<dir>` first.

### Issue 6: A rule "replaced" by name is merged instead {#issue-6}

**Issue:** OpenShell behaviour, documented in the [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) chapter. **Status:** by design.

`openshell policy update --rule-name <existing> --add-endpoint ...` adds binaries and endpoints to the existing rule. To change a rule: `--remove-rule <name> --wait`, then add it again.

## Chapter issues, by page

| Page | Anchor | Issue |
| --- | --- | --- |
| [Operators]({{< relref "agent-security/sandbox/operators" >}}) | `#issue-1` | the MCP Gateway operator must share RHCL's namespace (`mcp-gateway-olm-dependency-namespace`) |
| [Platform]({{< relref "agent-security/sandbox/platform" >}}) | `#issue-1`, `#issue-2` | Kuadrant resolves dependencies once at start-up; the MCP lifecycle operator's open NetworkPolicy (`mcp-lifecycle-operator-open-networkpolicy`) |
| [The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) | `#issue-1` | a legacy-type provider delivers no credential (`openshell-legacy-provider-no-credential`) |
| [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) | `#issue-1`, `#issue-2` | the gateway controller defaults to a LoadBalancer Service (`openshift-gateway-controller-loadbalancer-default`); the extension's `targetRef.namespace` default is not applied (`mcp-gateway-extension-targetref-namespace-default`) |
| [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) | `#issue-1` | the egress proxy trusts public roots only (`openshell-egress-proxy-custom-ca`) |
| [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) | `#issue-1`, `#issue-2` | in-place policy module load (`kuadrant-wasm-inplace-reload`); the agent's client reports a 403 as a network error (python-sdk#2110) |
| [SPIRE]({{< relref "agent-security/agent-identity/spire" >}}) | `#issue-1` | the operator's default Route host exceeds 63 characters (`ztwim-managed-route-host-length`) |
| [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) | `#issue-1`, `#issue-2`, `#issue-3` | federated-jwt only in realms created with the feature on (`keycloak-federated-jwt-builtin-flow`); the SPIFFE identity provider's trust domain goes in `issuer` (`keycloak-spiffe-idp-config-key-docs`); a broker-only token cannot refresh itself (`openshell-subject-token-refresh-mtls-gateway`) |
| [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) | `#issue-1` | the exchanged token is cached for `cache_ttl_seconds` (revocation lag) |
| [The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) | `#issue-1`, `#issue-2` | the broker forwards no trace context (mcp-gateway#575, `mcp-gateway-broker-trace-propagation`); the wasm shim fails requests on unsupported response fields (`kuadrant-wasm-shim-okhttpresponse-unsupported-fields`) |

## Trackers referenced

| Reference | Where |
| --- | --- |
| modelcontextprotocol/python-sdk#2110 | the agent's MCP client surfaces a non-2xx as a dropped connection; the example image carries a backport |
| Kuadrant/mcp-gateway#575 | the broker does not propagate trace context |
| keycloak/keycloak#42634, #43394 | federated-jwt client authentication details |
| NVIDIA/OpenShell#1987, #1970 | provider profile and token-grant behaviour |
| not yet filed | drafts under `docs/upstream-issues/`, listed in its `INDEX.md`; the owner files them |
