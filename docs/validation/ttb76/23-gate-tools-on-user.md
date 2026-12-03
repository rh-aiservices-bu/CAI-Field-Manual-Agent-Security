# Gate tools on the user, ttb76. 2026-12-02T20:20Z

## the two policies and the broker metadata
authpolicy.kuadrant.io/mcp-auth-policy created
authpolicy.kuadrant.io/mcp-authz-policy created
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway configured

## scripts/gateway-rollout.sh
[20:20:39] waiting for authpolicy.kuadrant.io/mcp-auth-policy to be Enforced
[20:20:41] waiting for authpolicy.kuadrant.io/mcp-authz-policy to be Enforced
[20:20:58] restarting the gateway Envoy (attempt 1)
[20:21:32] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects

## policy status
NAME               ACCEPTED   ENFORCED
mcp-auth-policy    True       True
mcp-authz-policy   True       True

## without a token
$ scripts/mcp-call.sh list
initialize -> HTTP 401

{"error":"Unauthorized","message":"Authentication required."}
command terminated with exit code 1

## with the operator token
$ TOKEN=$(scripts/kc-token.sh); scripts/mcp-call.sh -t "$TOKEN" list
initialize -> HTTP 200
tools/list -> HTTP 200
$ scripts/mcp-call.sh -t "$TOKEN" call telemetry_get_reservoir_level {}
initialize -> HTTP 200
tools/call telemetry_get_reservoir_level -> HTTP 200
{"jsonrpc":"2.0","id":3,"result":{"content":[{"text":"{\n  \"level_pct\": 63.45,\n  \"inflow_pct_s\": 0.2475,\n  \"outflow_pct_s\": 0.243,\n  \"capacity_m3\": 5000\n}","type":"text"}],"isError":false,"structuredContent":{"level_pct":63.45,"inflow_pct_s":0.2475,"outflow_pct_s":0.243,"capacity_m3":500

## .well-known advertises the realm
{"resource_name":"MCP Gateway (agentsec)","resource":"http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp","authorization_servers":["https://sso.apps.ocp.ttb76.sandbox3447.opentlc.com/realms/agentsec"],"bearer_methods_supported":["header"],"scopes_supported":["openid","groups","roles"]}


## revoke a role, and the same call is refused 20:22Z
$ scripts/kc-tool-role.sh revoke telemetry-mcp get_reservoir_level
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:22:29Z)
$ TOKEN=$(scripts/kc-token.sh)   # a NEW token: roles are read from the token, so the old one would still pass
$ scripts/mcp-call.sh -t "$TOKEN" call telemetry_get_reservoir_level {}
initialize -> HTTP 200
tools/call telemetry_get_reservoir_level -> HTTP 403
$ scripts/mcp-call.sh -t "$TOKEN" call telemetry_get_pump_status {"pump_id":4}   # a role the operator still holds
tools/call telemetry_get_pump_status -> HTTP 200

## Authorino saw it
{"level":"info","ts":"2026-12-02T20:22:31Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"37f11d63-eedb-4e5d-85ec-6b669f0f1f24","authorized":false,"response":"PERMISSION_DENIED","object":{"code":7,"message":"Unauthorized"}}
$ scripts/kc-tool-role.sh grant telemetry-mcp get_reservoir_level
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:22:35Z)

## the agent with the operator's token (stage: user-token) 20:22Z
$ examples/hermes/prepare-files.sh --stage user-token --tracing
stage user-token + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml 
✓ Upload complete
$ scripts/sandbox-policy-rules.sh keycloak_token $KC_HOST 443 /usr/bin/python3 /usr/bin/python3.12
✓ Policy version 8 loaded (active version: 8)
Hermes is up on 127.0.0.1:8080
## the token file Hermes sends, decoded
azp: mcp-gateway | preferred_username: operator | roles: 18 | exp: 1796244776 (2026-12-02T20:52:56Z)

## ask
The reservoir level is 63.45%.

## revoke, restart the agent (fresh token), ask again
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:23:16Z)
Hermes is up on 127.0.0.1:8080
The reservoir level is 62% of capacity, with an inflow rate of 0.42% per second and an outflow rate of 0.41% per second.
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:23:39Z)

## (redo, each question in a fresh session: the earlier post-revoke answer came from conversation history, no tool was called) 20:27Z
$ scripts/kc-tool-role.sh revoke telemetry-mcp get_reservoir_level
revoke: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:27:53Z)
$ openshell sandbox exec --name hermes -- start-hermes   # fresh token
Hermes is up on 127.0.0.1:8080
> Use your tools: what is the current reservoir level in percent?
I cannot retrieve the reservoir level due to insufficient permissions.

## the refusal, at the gateway
[2026-12-02T20:28:12.388Z] "POST /mcp HTTP/1.1" 403 -  - "-" 111 104 3 - "10.129.2.31" "python-httpx/0.28.1" "3110bbc5-9b99-4409-acc8-87cc3576221a" "telemetry-mcp.mcp.loc
{"level":"info","ts":"2026-12-02T20:28:12Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"3110bbc5-9b99-4409-acc8-87cc3576221a","authorized":false,"response":"PERMISSION_DENIED",

## grant it back, ask again (fresh token, fresh session)
grant: tool:get_reservoir_level on agentsec-agentops/telemetry-mcp for operator (20:28:20Z)
Hermes is up on 127.0.0.1:8080
> Use your tools: what is the current reservoir level in percent?
The current reservoir level is at 61% of capacity.
