# Manifests

One directory per chapter, named for the section and chapter it belongs to.
Plain `*.yaml` is applied as-is (`oc apply -k <dir>` where a `kustomization.yaml`
exists, `oc apply -f` otherwise). `*.yaml.tmpl` files take their values from
`scripts/env.sh` and are rendered with `scripts/render.sh` (envsubst with an explicit variable list, so `$HOME` inside an inline script survives):

```sh
source scripts/env.sh
scripts/render.sh manifests/a3-openshell/namespace.yaml.tmpl | oc apply -f -
```

Nothing in this tree holds a secret. Passwords and keys are read from the
environment at apply time, or created with `oc create secret` by the chapter.

| Directory | Chapter | Applied how |
| --- | --- | --- |
| `a1-operators/` | Operators | `oc apply -k`, then `scripts/approve-installplans.sh` |
| `a2-platform/` | Platform | `oc apply -k` per sub-directory, in order |
| `a3-openshell/` | The OpenShell gateway | `scripts/render.sh` + `helm upgrade --install` with `values-openshell.yaml` |
| `a4-sandbox/` | Sandbox the agent | reference only; `openshell` commands do the work |
| `a5-tools/` | Tools through one door | `scripts/render.sh`; `scripts/mcp-register.sh` per server |
| `a6-tracing/` | The agent's own traces | `scripts/render.sh` |
| `a7-console/` | Connect a UI | `scripts/relay-set-host.sh` |
| `b1-keycloak/` | Keycloak | `oc apply -k operator/`, then `instance/` |
| `b2-realm/` | The realm | `scripts/realm-apply.sh <tools.tsv>` |
| `b3-gate/` | Gate tools on the user | `scripts/render.sh`, then `scripts/gateway-rollout.sh` |
| `c1-spire/` | SPIRE | `oc apply -k operator/`, then `instance/01..05` in order |
| `c2-identity/` | Attested identity | `helm upgrade` with the extra values file; scripts for the realm delta and provider |
| `c3-intersection/` | Enforce user and agent | `scripts/render.sh`, then `scripts/gateway-rollout.sh` |
| `d1-provenance/` | The verified actor in MLflow | `scripts/provenance-apply.sh` |

Each directory has a README naming its files. The worked example's own
manifests (plant, MCP servers, console) are under `examples/hermes/manifests/`.
