# Enforce user and agent

| File | What |
| --- | --- |
| `mcp-authz-policy.yaml.tmpl` | the gate's authorization policy with the second predicate: `azp == ${AGENT_SPIFFE_ID}` |
| `role-watch.yaml.tmpl` | Deployment that notices a tool-role change in the realm, re-stamps the operator token and (optionally) restarts the agent in the sandbox |

Re-apply the policy, then `scripts/gateway-rollout.sh`. The role watch reads Secrets
`realm-admin-credentials` and `operator-credentials` (created by the chapter) and
takes `AGENT_RESTART_CMD` from the environment at render time (example: `start-hermes`).
