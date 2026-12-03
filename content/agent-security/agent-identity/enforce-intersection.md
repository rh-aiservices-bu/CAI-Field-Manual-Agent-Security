---
title: "Enforce User and Agent"
description: "Add one predicate to the gateway policy so a tool call passes only when the human holds the role and the caller is the attested agent; prove all four cases."
weight: 33
---

Add one predicate to the gateway policy so a tool call passes only when the human holds the role and the caller is the attested agent; prove all four cases.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

The visitor's pass from the last chapter has two names on it. Until now the guard only read one. This chapter has the guard read both: a tool call passes only when the operator holds the role **and** the caller is the attested agent. Holding every permission in the realm is no longer enough on its own; being the agent is not enough on its own either.

The second half is a single line of policy, because Keycloak already did the hard part when it minted the token: the roles in it are the operator's roles intersected with what the agent may be delegated. The gateway only has to check the role and the agent's name.

![Four cases](images/intersection-matrix.svg)

The second thing this chapter is about is time. A role revoked in Keycloak takes effect on the agent's next tool call only if the token the gateway sees is fresh, and the exchanged token is cached for five minutes. You will see the lag happen, and then remove it with a small watcher that reacts to a role change within seconds.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Red Hat Connectivity Link / Authorino | 1.4.3 | `AuthPolicy` with CEL predicates; patterns in one block are AND-ed. |
| OpenShell | 0.0.116 | `cache_ttl_seconds: 300` on the token grant; `provider update` invalidates the cache. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | All four cases were driven through the real agent and read back from Authorino and the gateway's log. |

## Prerequisites

* [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) complete: the agent calls tools with an exchanged token, the re-stamp keeper runs, Secrets `operator-credentials` and `realm-admin-credentials` exist.
* `source scripts/env.sh; source examples/hermes/env.sh`, the Pod-variant wrapper if you use it, and `KC_REALM_ADMIN_PASSWORD` exported for `scripts/kc-tool-role.sh`.

## Installation

### Step 1: The second predicate

`manifests/c3-intersection/mcp-authz-policy.yaml.tmpl` is the gate's authorization policy from the [user section]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) with one pattern added. Patterns inside one `patternMatching` block are AND-ed, so this narrows rather than replaces:

```yaml
            - predicate: "has(auth.identity.azp) && auth.identity.azp == '${AGENT_SPIFFE_ID}'"
```

The value compared against is the sandbox's SPIFFE ID, because the agent client's id in the realm *is* that SPIFFE ID. There is deliberately no fallback: if attestation stops working, calls are refused rather than quietly accepted on a password-grant token.

```sh
scripts/render.sh manifests/c3-intersection/mcp-authz-policy.yaml.tmpl | oc apply -f -
scripts/gateway-rollout.sh
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
authpolicy.kuadrant.io/mcp-authz-policy configured
[20:38:07] waiting for authpolicy.kuadrant.io/mcp-authz-policy to be Enforced
[20:38:24] restarting the gateway Envoy (attempt 1)
[20:38:58] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects
Hermes is up on 127.0.0.1:8080
```

The rollout script exists because Kuadrant's policy module must load into a *fresh* Envoy; the reason is in the [gate chapter's issue]({{< relref "agent-security/user-permissions/gate-tools-on-user#issue-1" >}}). The agent's MCP session does not survive the restart, hence `start-hermes`.

### Step 2: The role watch

The re-stamp keeper renews the operator's token every 15 minutes. That is too slow for a revocation to feel real. `role-watch` polls the realm every 5 seconds for the operator's `tool:*` roles and, on any change, re-stamps immediately (dropping the cached exchanged tokens) and runs `AGENT_RESTART_CMD` inside the sandbox so the agent re-lists its tools. The example sets `AGENT_RESTART_CMD=start-hermes`; leave it empty for an agent that reconnects on its own.

```sh
scripts/render.sh manifests/c3-intersection/role-watch.yaml.tmpl | oc apply -f -
oc rollout status deploy/role-watch -n "$NS"
oc logs -n "$NS" deploy/role-watch --tail=1
```

Expected output:

```text
[20:42:04] watching operator's tool roles (hash 6da13a320250189e, 18 roles) every 5s
```

## Verification

Ask the agent a question that forces a tool call, with a request number in it. Hermes derives a session from an identical first message and would otherwise answer a repeated question from history, without calling anything.

```sh
ask() { openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c "curl -s -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H 'content-type: application/json' \
  -d '{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"$1 (request $RANDOM)\"}]}' | jq -r .choices[0].message.content"; }
decisions() { oc logs -n kuadrant-system deploy/authorino --since=90s | grep '"outgoing authorization response"' | jq -r '[.ts, .authorized, .response] | @tsv' | tail -3; }
```

### Case 1: the agent, acting for an operator who holds the role

```sh
ask "Use your tools: what is the reservoir level in percent? One sentence."
```

Expected output:

```text
The reservoir level is currently 62 percent.
```

### Case 2: the operator's own token, all 18 roles, not the agent

```sh
TOKEN=$(scripts/kc-token.sh)
scripts/mcp-call.sh -t "$TOKEN" call telemetry_get_reservoir_level '{}'
```

Expected output:

```text
initialize -> HTTP 200
tools/call telemetry_get_reservoir_level -> HTTP 403
{"jsonrpc":"2.0","error":{"code":-32600,"message":"Forbidden: Insufficient permissions for this tool."}}
```

This token holds every role in the realm, and `azp` is `mcp-gateway`, the public client. The first predicate passes; the second does not. In the user section this exact call returned 200.

### Case 3: the agent, after the operator lost the role

```sh
scripts/kc-tool-role.sh revoke telemetry-mcp get_reservoir_level
sleep 20; oc logs -n "$NS" deploy/role-watch --since=30s
ask "Use your tools: what is the reservoir level in percent? One sentence."
decisions
```

Expected output:

```text
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:47:20Z)
[20:47:21] tool roles changed (18 -> 17 roles)
[20:47:21] re-stamped mcp (cache dropped)
[20:47:21] restarting the agent: openshell sandbox exec --name hermes -- start-hermes
[20:47:28] agent restarted
I do not have sufficient permissions to retrieve the reservoir level.
2026-12-02T20:47:54Z	false	PERMISSION_DENIED
```

Read the decision from Authorino, not from the agent's sentence. On the test cluster the model once answered a revoked question with an invented number; the gateway's record is the one that counts, and it is also what the next chapter writes into the trace.

### Case 4: grant it back

```sh
scripts/kc-tool-role.sh grant telemetry-mcp get_reservoir_level
sleep 20
ask "Use your tools: what is the reservoir level in percent? One sentence."
decisions
```

Expected output:

```text
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:48:03Z)
The reservoir level is 78%.
2026-12-02T20:48:08Z	true	OK
```

### What happens without the role watch

The first attempt at case 3 on the test cluster was run with the watch not yet deployed: revoke at 20:39:22, agent restarted, question asked at 20:39:54. Authorino said `authorized=true` and the agent answered. The re-stamp keeper's log explains it: its last run was at 20:34:25 and its next at 20:40:12. Between a revoke and the next re-stamp the supervisor keeps serving the exchanged token it cached, which still carries the role. That window is `cache_ttl_seconds` (300 s) at most, or whatever remains of the keeper's interval, whichever comes first. The role watch closes it to a few seconds. See [Issue 1](#issue-1).

## Issue 1: A revoked role keeps working until the exchanged token is re-minted {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide ([draft](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security/blob/main/docs/upstream-issues/openshell-token-grant-cache-revocation-lag.md)).
**Status:** Worked around with `role-watch`.

### Symptoms

A role is revoked in Keycloak; the agent is restarted; the same tool call still returns 200 for up to five minutes.

### Diagnosis

The gateway's AuthPolicy reads `resource_access` from the token it is handed. The supervisor caches the exchanged token for `cache_ttl_seconds` (300 s in the profile) and serves it to every request in that window. The minimum TTL is 1 s; there is no no-cache setting, and a smaller TTL means one exchange per call.

```sh
oc logs -n "$NS" deploy/operator-token-restamp --tail=3
```

### Workaround

A `provider update` on the subject credential bumps the provider revision in the cache key and drops every cached token. `role-watch` does that within 5 seconds of a role change, then restarts the agent so it re-lists its tools. Without it, revocation lands at the next re-stamp (15 minutes) or cache expiry (5 minutes).

> [!NOTE]
> Cost: a second pod holding the realm admin's password and the operator's password, polling Keycloak every 5 seconds. Keycloak's event listener would replace the polling but is a server-wide setting.

## Next step

[The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) makes the gateway write both names down on every allowed call and files that record inside the agent's own trace.
