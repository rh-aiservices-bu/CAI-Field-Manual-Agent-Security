---
title: "Attested Identity"
description: "Let the OpenShell gateway and sandbox fetch badges, teach Keycloak to trust them, and replace the agent's password with a two-step token exchange."
weight: 32
---

Let the OpenShell gateway and sandbox fetch badges, teach Keycloak to trust them, and replace the agent's password with a two-step token exchange.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

In the [gate chapter]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) the agent got its token the way a person does: with the operator's password, held inside the sandbox. That works, and it is exactly the thing this chapter removes. A password in a box that reads untrusted text is a password waiting to be exfiltrated.

Picture a visitor's badge at a secure site. The visitor (the operator) has authorised an escort (the agent) to act for them. The escort does not get the visitor's own badge. Instead the front desk, which has verified the escort's identity on sight, issues a one-day pass that says *visiting on behalf of X, escorted by Y*. Both names are on the pass; the guard at each door checks both.

That is what happens here, in two exchanges with Keycloak. The OpenShell gateway holds the operator's token (the sandbox never sees it) and, proving itself with **its** badge, asks Keycloak for an intermediate token addressed to one specific sandbox. That sandbox's supervisor, proving itself with **its** badge, trades the intermediate token for the final one: `sub` is the operator, `azp` is the sandbox's SPIFFE ID. The supervisor then *places* that token on the agent's request at the door. The agent sends no credential at all, holds no password, and cannot leak what it does not have.

![Two exchanges, two badges](images/token-exchange.svg)

The shape of the token the gateway sees changes for the third time in this manual:

![What the token carries, section by section](images/claim-evolution.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShell | 0.0.116 | `server.providerTokenGrants.spiffe.enabled` mounts the Workload API into gateway and sandbox pods; profiles with `token_grant: token_exchange`. Shipped in [OpenShell PR #1970](https://github.com/NVIDIA/OpenShell/pull/1970), the implementation of [issue #1987](https://github.com/NVIDIA/OpenShell/issues/1987). |
| Red Hat build of Keycloak | 26.4.18 | Features `spiffe` and `client-auth-federated` (the `federated-jwt` client authenticator, [keycloak#42634](https://github.com/keycloak/keycloak/issues/42634)) already on from the [Keycloak chapter]({{< relref "agent-security/user-permissions/keycloak" >}}). The `iss`-handling fix [keycloak#43394](https://github.com/keycloak/keycloak/issues/43394) is included. |
| SPIRE | via ZTWIM 1.1.3 | From the [previous chapter]({{< relref "agent-security/agent-identity/spire" >}}). |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every output below was seen. |

## Prerequisites

* The whole [sandbox section]({{< relref "agent-security/sandbox" >}}): gateway, sandbox, tools, tracing.
* [The realm]({{< relref "agent-security/user-permissions/realm" >}}) and the [gate on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}).
* [SPIRE]({{< relref "agent-security/agent-identity/spire" >}}) with its discovery endpoint answering.
* In your shell: `source scripts/env.sh; source examples/hermes/env.sh`, plus the Pod-variant wrapper `source scripts/openshell-via-pod.sh` if you run the CLI in the cluster. Export `KC_REALM_ADMIN_PASSWORD` and `OPERATOR_PASSWORD` from the realm chapter.

## Installation

### Step 1: Give the gateway a badge

One Helm value, layered on the values from the [gateway chapter]({{< relref "agent-security/sandbox/openshell-gateway" >}}):

```yaml
server:
  providerTokenGrants:
    spiffe:
      enabled: true
```

```sh
helm upgrade "$OPENSHELL_RELEASE" charts/vendor/helm-chart-0.0.116.tgz -n "$NS" \
  -f manifests/a3-openshell/values-openshell.yaml \
  -f manifests/c2-identity/values-openshell-spiffe.yaml --wait --timeout 10m
oc get pod "${OPENSHELL_RELEASE}-0" -n "$NS" -o jsonpath='{range .spec.volumes[*]}{.name}{" "}{.csi.driver}{"\n"}{end}' | grep spiffe
```

Expected output:

```text
Release "agentsec-openshell" has been upgraded. Happy Helming!
spiffe-workload-api csi.spiffe.io
```

The gateway pod now has the Workload API socket, so its SPIFFE ID is `spiffe://agentops.lab/ns/<ns>/sa/<release>` (`$BROKER_SPIFFE_ID`). Sandboxes created from now on get the socket too, as `.../sa/<release>-sandbox` (`$AGENT_SPIFFE_ID`). Existing sandboxes do not change; Step 6 recreates the example's.

### Step 2: Teach the realm to trust badges

A `KeycloakRealmImport` applies once, so this delta goes through the admin REST API. The script is idempotent: run it twice and the second run reports "already present" for everything.

```sh
scripts/apply-realm-identity.sh
```

Expected output:

```text
realm agentsec on https://sso.apps.ocp.<cluster>.example.com
  idp spiffe: created (spiffe://agentops.lab, https://spire-oidc.apps.ocp.<cluster>.example.com/keys)
  flow clients-federated: copied from clients
  execution federated-jwt: ALTERNATIVE
  realm clientAuthenticationFlow: clients-federated
  client delegation-broker: created <- spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell
  mapper aud-delegation-broker: created
  mapper preferred-username: already present
  client spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox: created
  mapper aud-mcp-gateway-resource: created
  mapper preferred-username: created
  mapper aud-agent: created
  per-tool scopes: 18 created, 0 already present (all attached to the agent client as default)
done. The agent client's id is the azp the gateway will see: spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox
```

What it created, and why each piece exists:

| Object | Why |
| --- | --- |
| Identity provider `spiffe` | SPIRE as an issuer Keycloak trusts: trust domain plus the `/keys` URL from the previous chapter. See [Issue 1](#issue-1) for the field name. |
| Flow `clients-federated`, bound as the realm's client authentication flow | A copy of the built-in flow with the `federated-jwt` authenticator added. Needed because the realm was created before the feature was on; see [Issue 2](#issue-2). |
| Client `delegation-broker` | The OpenShell gateway, authenticating with its badge (`jwt.credential.sub` = the gateway's SPIFFE ID). One gateway can act for any number of users, so this is not "the agent". |
| Client named `spiffe://.../sa/<release>-sandbox` | The sandbox. Its client id **is** the SPIFFE ID, because OpenShell addresses the intermediate token to the supervisor's SVID subject and Keycloak resolves the final exchange's client from that audience. `fullScopeAllowed: false`, so its baseline is zero roles. |
| 18 `tool-<name>` client scopes, default on the agent client | Each maps to one `tool:<name>` role. With `fullScopeAllowed: false` these are the only source of roles in the final token, and a token only carries a role the operator holds too: Keycloak computes the intersection. |
| Audience mappers | RFC 8693 requires the requesting client in the subject token's `aud`, and the issued token to carry the audience requested. Without them the exchanges fail with `Client is not within the token audience` and `Requested audience not available`. |

The realm's clients afterwards:

| clientId | authenticator | fullScopeAllowed | jwt.credential.sub | default scopes |
| --- | --- | --- | --- | --- |
| `agentsec-agentops/control-mcp` | client-secret | True | | |
| `agentsec-agentops/maintenance-mcp` | client-secret | True | | |
| `agentsec-agentops/telemetry-mcp` | client-secret | True | | |
| `delegation-broker` | federated-jwt | True | `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell` | roles, groups |
| `mcp-gateway` | client-secret | True | | roles, groups |
| `spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox` | federated-jwt | False | the same SPIFFE ID | roles, groups + 18 `tool-*` |

### Step 3: Store the operator's token behind a token-exchange profile

The profile `profiles/mcp-token-exchange-profile.yaml.tmpl` describes a credential OpenShell does not store but mints per request: `grant_type: token_exchange`, signed with `client_assertion_type: ...:jwt-spiffe`, from a stored `operator_token`, cached `cache_ttl_seconds: 300`, delivered only to the MCP Gateway's host and `/mcp` path.

```sh
scripts/seed-mcp-provider.sh
```

Expected output:

```text
Provider profile lint passed.
Imported 1 provider profile.
profile mcp-token-exchange imported
✓ Created provider mcp
provider mcp created
NAME   TYPE                CREDENTIAL_KEYS   CONFIG_KEYS
model  model-endpoint      1                 0
mcp    mcp-token-exchange  1                 0
```

The script minted a token for the operator with the password grant and stored it as the provider's `operator_token`. That token is *broker-only*: the gateway uses it, the sandbox never receives it.

### Step 4: The credential Secrets for the keepers

Two small Deployments in this and the next chapter need the operator's password and the realm admin's password. They read them from Secrets you create now; nothing in the repository holds them.

```sh
oc create secret generic operator-credentials -n "$NS" --from-literal=password="$OPERATOR_PASSWORD"
oc create secret generic realm-admin-credentials -n "$NS" --from-literal=password="$KC_REALM_ADMIN_PASSWORD"
```

### Step 5: Keep the operator's token alive

The stored operator token expires after the realm's 30 minutes, and OpenShell cannot refresh a broker-only credential ([Issue 4](#issue-4)). A small Deployment mints a fresh one every 15 minutes and runs `openshell provider update`.

```sh
scripts/render.sh manifests/c2-identity/operator-token-restamp.yaml.tmpl | oc apply -f -
oc rollout status deploy/operator-token-restamp -n "$NS"
oc logs -n "$NS" deploy/operator-token-restamp --tail=1
```

Expected output:

```text
[20:34:25] re-stamped mcp (cached exchanged tokens dropped); next in 900s
```

The second half of that line matters in the next chapter: a `provider update` bumps the provider's revision, which is part of the supervisor's cache key, so every cached exchanged token is dropped at the same time.

### Step 6: Recreate the sandbox with both providers

A sandbox's providers are bound when it is created. Delete the example sandbox and create it again with the model provider and the new MCP provider:

```sh
openshell sandbox delete "$SANDBOX_NAME"
openshell sandbox create --name "$SANDBOX_NAME" --from "$AGENT_IMAGE" --cpu 2 --memory 4Gi --no-tty --detach \
  --provider "$MODEL_PROVIDER" --provider "$MCP_PROVIDER"
oc get pods -n "$NS" -l agents.x-k8s.io/sandbox-name-hash -o jsonpath='{range .items[0].spec.volumes[*]}{.name}{" "}{.csi.driver}{"\n"}{end}' | grep spiffe
```

Expected output:

```text
✓ Deleted sandbox hermes
Created sandbox: hermes
  [13.4s] Image pulled
spiffe-workload-api csi.spiffe.io
```

Dynamic network rules do not survive a recreate. Open the three doors again:

```sh
scripts/sandbox-policy-rules.sh model_endpoint "$MODEL_HOST" 443 $AGENT_BINARIES
scripts/sandbox-policy-rules.sh mcp_gateway "$MCP_GATEWAY_HOST" 8080 $AGENT_BINARIES
scripts/sandbox-policy-rules.sh mlflow_tracing "mlflow-relay.${NS}.svc.cluster.local" 8788 $AGENT_BINARIES
```

Note what is **not** opened: the door to Keycloak. The agent no longer talks to it.

### Step 7: Start the agent without a credential

```sh
examples/hermes/prepare-files.sh --stage attested --tracing
grep -E "MCP_PASSWORD|MCP_TOKEN_URL|MCP_TOKEN_PLACEHOLDER" out/hermes/hermes-env.sh
openshell sandbox upload "$SANDBOX_NAME" out/hermes /sandbox
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
stage attested + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml
export MCP_PASSWORD=''
export MCP_TOKEN_URL=''
export MCP_TOKEN_PLACEHOLDER='${MCP_GATEWAY_TOKEN}'
✓ Upload complete
Hermes is up on 127.0.0.1:8080
```

No password, no token URL. The one value that remains is a marker: Hermes' MCP client insists on sending *something* as a bearer, so the image's refresher writes the literal string `${MCP_GATEWAY_TOKEN}` into the token file. It is not a placeholder OpenShell resolves. For a credential minted by a token grant, the supervisor's proxy **replaces the Authorization header** on every request to the profile's endpoint with the token it just minted. Whatever the agent sends there is overwritten, and `MCP_GATEWAY_TOKEN` is never in the sandbox's environment. For your own agent, send nothing.

## Verification

Ask the agent something that needs a tool:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'curl -s -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "content-type: application/json" \
  -d "{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"Use your tools: what is the status of pump 4? One sentence.\"}]}" \
  | jq -r .choices[0].message.content'
```

Expected output:

```text
Pump 4 is running at 100% speed with elevated vibration at 6.57 mm/s, above the 4.5 mm/s threshold for a developing fault.
```

Now the evidence that it happened without a credential in the box. Inside the sandbox, only the model placeholder exists:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'env | grep -E "OPENAI_API_KEY|MCP_GATEWAY_TOKEN"'
```

Expected output:

```text
OPENAI_API_KEY=openshell:resolve:env:v18428030930700489439_OPENAI_API_KEY
```

The OpenShell gateway performed the first exchange:

```sh
oc logs -n "$NS" "${OPENSHELL_RELEASE}-0" --since=5m | grep -o 'path="/openshell.v1.OpenShell/[A-Za-z]*"' | sort | uniq -c
```

Expected output:

```text
      1 path="/openshell.v1.OpenShell/CreateSandbox"
      1 path="/openshell.v1.OpenShell/ExchangeProviderSubjectToken"
      1 path="/openshell.v1.OpenShell/IssueSandboxToken"
```

And Authorino accepted the final token at the gateway:

```sh
oc logs -n kuadrant-system deploy/authorino --since=5m | grep '"outgoing authorization response"' | tail -1
```

Expected output:

```text
{"level":"info","ts":"2026-12-02T20:37:00Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"3e6327c0-...","authorized":true,"response":"OK"}
```

The gate still only checks the operator's role at this point. The [next chapter]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) adds the check on `azp`, and the [provenance chapter]({{< relref "agent-security/provenance/verified-actor" >}}) makes the gateway write both names down, which is where you will read `azp = spiffe://.../sa/agentsec-openshell-sandbox` in plain text.

## Issue 1: Keycloak's SPIFFE identity provider takes the trust domain in `issuer` {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/keycloak-spiffe-idp-config-key-docs.md)).
**Status:** Worked around in `scripts/apply-realm-identity.sh`.

### Symptoms

Creating the identity provider with a `trustDomain` config key, which is what the UI label suggests, fails with HTTP 400 `Invalid trust domain name`.

### Diagnosis

`SpiffeIdentityProviderConfig.getTrustDomain()` reads `IdentityProviderModel.ISSUER`. The trust domain goes in `config.issuer`, as `spiffe://<name>` matching `^spiffe://[a-z0-9.\-_]*$`.

### Workaround

The script sends `{"issuer": "spiffe://agentops.lab", "bundleEndpoint": "https://spire-oidc.<domain>/keys"}`.

> [!NOTE]
> Cost: none, once known.

## Issue 2: The `federated-jwt` authenticator only reaches realms created with the feature on {#issue-2}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/keycloak-federated-jwt-builtin-flow.md)).
**Status:** Worked around by copying and rebinding the flow.

### Symptoms

With both features enabled on the Keycloak CR, a client set to `clientAuthenticatorType: federated-jwt` still fails every exchange with `invalid_client` / `client_not_found`.

### Diagnosis

Keycloak adds the `federated-jwt` execution to a realm's built-in `clients` flow only when `client-auth-federated` is on *at realm creation*. A realm created earlier keeps the four stock executions, and the admin API refuses to add one: `It is illegal to add execution to a built in flow`.

### Workaround

`scripts/apply-realm-identity.sh` copies the built-in flow to `clients-federated`, adds the execution as `ALTERNATIVE` (so secret-authenticated clients keep working), and binds the copy as the realm's client authentication flow. On a realm created with the features on this is a harmless no-op.

> [!NOTE]
> Cost: one extra flow object per realm. The manual's Keycloak chapter turns both features on before any realm exists so that a fresh install never needs this; the copy is still made for safety.

## Issue 3: Every `federated-jwt` failure reports `client_not_found` {#issue-3}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/keycloak-federated-jwt-error-reporting.md)).
**Status:** No fix; diagnosis by elimination.

### Symptoms

An exchange fails with `{"error":"invalid_client","error_description":"Invalid client or Invalid client credentials"}` or `client_not_found`, whether the real cause is a wrong `jwt.credential.sub`, a badge for a different trust domain, an unreachable bundle endpoint, or two clients sharing the same `jwt.credential.sub`.

### Diagnosis

`FederatedJWTClientAuthenticator` never calls `context.setClient()`, so every failure inside it reports the client lookup as the error. Check, in order: the client exists with `clientAuthenticatorType: federated-jwt` and `jwt.credential.issuer: spiffe`; its `jwt.credential.sub` equals the badge's `sub` exactly (the realm listing above); no other client carries the same `sub` (`Multiple clients matches attributes`); the realm's client authentication flow contains `federated-jwt`; `curl -sk "${SPIRE_BUNDLE_ENDPOINT}"` answers from where Keycloak runs.

### Status

Keycloak's server log (`oc logs -n keycloak keycloak-0`) carries the real reason at `WARN`. Read it first.

> [!NOTE]
> Cost: time. Nothing in the token response distinguishes the causes.

## Issue 4: OpenShell cannot refresh a broker-only subject token {#issue-4}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/openshell-subject-token-refresh-mtls-gateway.md)).
**Status:** Worked around with the re-stamp Deployment (Step 5).

### Symptoms

Thirty minutes after `seed-mcp-provider.sh`, every tool call fails: the first exchange is refused because the stored `operator_token` has expired.

### Diagnosis

A broker-only credential "cannot declare workload injection metadata such as env vars, static placement, refresh, or token grant metadata", so the gateway has no way to renew it. OpenShell's `--from-oidc-token` path would renew it natively but needs the gateway registered for OIDC login; ours authenticates the CLI with mTLS.

### Workaround

`operator-token-restamp` mints a fresh operator token by the password grant every 900 s and runs `openshell provider update`. It holds the operator's password (Secret `operator-credentials`) and the gateway's client certificate.

> [!NOTE]
> Cost: one pod that holds a password, which is the one bespoke piece in this design. Registering the gateway for OIDC would remove it.

## Issue 5: A token grant cannot narrow a token to the tool in flight {#issue-5}

**Issue:** not yet filed; documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/openshell-token-grant-per-tool-scope.md)).
**Status:** Limitation of the tested path; see the [experimental chapter]({{< relref "agent-security/experimental/per-tool-tokens" >}}).

### Symptoms

The realm defines one optional `tool-<name>` scope per tool so that a single exchange could ask for exactly one role. Attached as optional, every minted token carried zero roles and every call was refused.

### Diagnosis

OpenShell's `token_grant` takes a fixed `scopes` list per profile, and its `audience_overrides` select by host, port and path. MCP is one `/mcp` path with the tool named in the request body, so nothing can request a scope per call.

### Status

The `tool-*` scopes are attached as **default** scopes instead. The final token carries the operator's roles intersected with the agent's whole delegable set, so detaching a scope from the agent client refuses that tool for the agent while the operator keeps it. What is lost is per-call narrowing to one tool; a patched OpenShell that reads the tool name from the MCP body is the experimental chapter.

> [!NOTE]
> Cost: a token that names 18 permissions where one would do. The intersection still holds.

## Next step

[Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) adds the second question to the gate and proves all four cases.
