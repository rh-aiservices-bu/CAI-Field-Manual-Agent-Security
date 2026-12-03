# Enforce user and agent, ttb76. 2026-12-02T20:38Z

## the second predicate
authpolicy.kuadrant.io/mcp-authz-policy configured
            # The intersection.
            - predicate: "has(auth.identity.azp) && auth.identity.azp == 'spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox'"

$ scripts/gateway-rollout.sh
[20:38:07] waiting for authpolicy.kuadrant.io/mcp-authz-policy to be Enforced
[20:38:24] restarting the gateway Envoy (attempt 1)
[20:38:58] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects
Hermes is up on 127.0.0.1:8080

## case 1: the agent (exchanged token: operator + sandbox) -> answers
> Use your tools: what is the reservoir level?
The reservoir level is currently 62 percent.

## case 2: the operator's own token, ALL 18 roles, no agent -> refused
$ scripts/mcp-call.sh -t "$(scripts/kc-token.sh)" call telemetry_get_reservoir_level {}
tools/call telemetry_get_reservoir_level -> HTTP 403

## case 3: the agent, but the operator lost the role -> refused
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:39:22Z)
$ oc rollout restart deploy/operator-token-restamp   # or wait: the keeper re-stamps every 15 min, the role watch (below) does it at once
[20:34:25] re-stamped mcp (cached exchanged tokens dropped); next in 900s
Hermes is up on 127.0.0.1:8080
> Use your tools: what is the reservoir level?
The reservoir level is 88.1%.
{"level":"info","ts":"2026-12-02T20:39:20Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"d5eae1ff-b7b7-41bd-9bab-5280

## case 4: grant it back -> answers again
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:40:11Z)
Hermes is up on 127.0.0.1:8080
The reservoir level is currently 61.8 percent.

## case 3 checked at the gateway, not in the agent's words (Authorino decisions 20:39:20-20:40:15)
2026-12-02T20:39:20Z authorized=True OK
2026-12-02T20:39:20Z authorized=True OK
2026-12-02T20:39:20Z authorized=True OK
2026-12-02T20:39:20Z authorized=True OK
2026-12-02T20:39:20Z authorized=False PERMISSION_DENIED
2026-12-02T20:39:51Z authorized=True OK
2026-12-02T20:39:54Z authorized=True OK
2026-12-02T20:39:54Z authorized=True OK
2026-12-02T20:39:54Z authorized=True OK
2026-12-02T20:39:54Z authorized=True OK

## the mcps hop, same window
[2026-12-02T20:39:20.036Z] 200 10.131.0.123:8080
[2026-12-02T20:39:20.066Z] 202 10.131.0.123:8080
[2026-12-02T20:39:20.030Z] 403 10.131.0.123:8080

## the re-stamp keeper log (new pod)
[20:40:12] re-stamped mcp (cached exchanged tokens dropped); next in 900s

## the role watch (manifests/c3-intersection/role-watch.yaml.tmpl) 20:42Z
configmap/role-watch created
deployment.apps/role-watch created
networkpolicy.networking.k8s.io/openshell-gateway-ingress-from-role-watch created
deployment "role-watch" successfully rolled out
[20:42:04] watching operator's tool roles (hash 6da13a320250189e, 18 roles) every 5s

## revoke, and watch the keeper react
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:42:19Z)
[20:42:20] tool roles changed (18 -> 17 roles)
[20:42:20] re-stamped mcp (cache dropped)
[20:42:20] restarting the agent: openshell sandbox exec --name hermes -- start-hermes
[20:42:27] agent restarted

## ask (fresh session), then read the gateway, not the agent
> Use your tools: what is the reservoir level?
The reservoir level is 61.8% of capacity.
Authorino since the revoke (20:42:17):
  2026-12-02T20:42:24Z authorized=True OK
  2026-12-02T20:42:24Z authorized=True OK
  2026-12-02T20:42:24Z authorized=True OK
  2026-12-02T20:42:24Z authorized=True OK

## grant back; the watch restarts the agent again
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:43:06Z)
[20:43:09] tool roles changed (17 -> 18 roles)
[20:43:09] re-stamped mcp (cache dropped)
[20:43:09] restarting the agent: openshell sandbox exec --name hermes -- start-hermes
[20:43:16] agent restarted
> Use your tools: what is the reservoir level?
The reservoir level is currently 61.5%.
  2026-12-02T20:43:13Z authorized=True

## case 3, redone with unique questions (Hermes derives a session from an identical first message and answers from history) 20:47Z
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:47:20Z)
[20:47:21] tool roles changed (18 -> 17 roles)
[20:47:21] re-stamped mcp (cache dropped)
[20:47:21] restarting the agent: openshell sandbox exec --name hermes -- start-hermes
[20:47:28] agent restarted
> Use your tools: what is the reservoir level in percent? (request N)
I do not have sufficient permissions to retrieve the reservoir level.
Authorino:
   2026-12-02T20:47:54Z authorized=False PERMISSION_DENIED
   2026-12-02T20:47:54Z authorized=False PERMISSION_DENIED
  gateway: tool=get_reservoir_level status=403

## case 4: grant back
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:48:03Z)
  role watch restarted the agent: 1
> Use your tools: what is the reservoir level in percent? (request N)
The reservoir level is 78%.
Authorino:
   2026-12-02T20:48:08Z authorized=True OK
