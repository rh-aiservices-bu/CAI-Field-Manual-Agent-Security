# Connect a UI (optional)

| File | Creates |
| --- | --- |
| `agent-relay.yaml.tmpl` | `agent-relay:8787`, an nginx that holds the gateway's client certificate and forwards plain HTTP to the exposed sandbox service; plus the NetworkPolicy that lets it reach the gateway |

Render with `scripts/relay-set-host.sh <host>` after `openshell service expose`.
The UI itself is the example's (`examples/hermes/manifests/ui.yaml.tmpl`), pointed
at `http://agent-relay.<ns>.svc:8787`.
