# Tools through one door

| Path | Creates | Render with |
| --- | --- | --- |
| `gateway/parameters.yaml.tmpl` | the Envoy sizing ConfigMap the Gateway references | `scripts/render.sh f \| oc apply -f -` |
| `gateway/gateway.yaml.tmpl` | `Gateway/${GATEWAY_NAME}` with the `mcp` and `mcps` listeners | same |
| `gateway/extension.yaml.tmpl` | `MCPGatewayExtension` (the broker) | same |
| `gateway/broker-netpol.yaml.tmpl` | lets the controller probe the broker | same |
| `route-and-registration.yaml.tmpl` | one `HTTPRoute` + `MCPServerRegistration` per server | `scripts/mcp-register.sh <name> <prefix> "<hint>" [port]` |
| `network/isolation.yaml.tmpl` | default-deny ingress for the namespace | `scripts/render.sh f \| oc apply -f -` |

The MCP servers themselves are the example's business (`examples/hermes/manifests/`):
anything that answers streamable-HTTP MCP on a Service in this namespace can be
registered. Scripts: `scripts/gateway-rollout.sh` restarts Envoy and probes it
until it answers; `scripts/mcp-call.sh` is a one-file MCP client for checking
what the gateway does with and without a token.
