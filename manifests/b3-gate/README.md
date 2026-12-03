# Gate tools on the user

| File | Creates |
| --- | --- |
| `mcp-auth-policy.yaml.tmpl` | AuthPolicy on the `mcp` listener: a valid realm JWT or 401 |
| `mcp-authz-policy.yaml.tmpl` | AuthPolicy on the `mcps` listener: `tool:<name>` role under `<ns>/<server>` or 403 |
| `extension-oauth.yaml.tmpl` | the broker with `oauthProtectedResource` pointing at the realm |

Apply with `scripts/render.sh f | oc apply -f -` after `source scripts/env.sh`, then run
`scripts/gateway-rollout.sh`: Kuadrant's policy module must load into a *fresh*
Envoy (see the chapter's issue block). Nothing here holds a secret.
