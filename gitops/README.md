# GitOps

Argo CD `Application` examples over `manifests/`, and the Job that replaces
`scripts/approve-installplans.sh` under GitOps. Rendered and dry-run; not yet
synced by an Argo CD instance from this repository (see the appendix's status
note).

| File | What |
| --- | --- |
| `apps/operators.yaml` | `manifests/a1-operators` (kustomize) at sync wave -2 |
| `apps/platform.yaml` | `manifests/a2-platform` at a later wave; CRs carry `SkipDryRunOnMissingResource` through a kustomize overlay you add in your fork |
| `apps/keycloak-operator.yaml`, `apps/spire-operator.yaml` | the two other operator directories |
| `approve-installplans-job.yaml` | Sync-hook Job, same wave as the Subscriptions, approving only pinned CSVs |

## The templated directories

Argo CD does not run `envsubst`. Two ways to sync `*.yaml.tmpl` content:

1. **Render once into your fork.** `source scripts/env.sh; for f in manifests/<dir>/*.yaml.tmpl; do scripts/render.sh "$f" > rendered/<dir>/$(basename "${f%.tmpl}"); done` and commit `rendered/`. Simple; the values are then literal in git (none of them is a secret).
2. **Wrap in Helm.** A chart whose `values.yaml` holds the `env.sh` variables and whose templates are the `.tmpl` files with `${VAR}` replaced by `{{ .Values.VAR }}`. More work, one source of truth.

Secrets (`keycloak-db`, `operator-credentials`, `realm-admin-credentials`) are
created outside the repository in either case.
