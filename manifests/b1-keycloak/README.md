# Keycloak (RHBK 26.4)

| Path | Creates | Apply |
| --- | --- | --- |
| `operator/` | namespace `keycloak`, OperatorGroup, Subscription `rhbk-operator` (stable-v26.4, 26.4.18, Manual) | `oc apply -k manifests/b1-keycloak/operator && scripts/approve-installplans.sh manifests/b1-keycloak/pins.txt` |
| `instance/postgresql.yaml` | PostgreSQL 16 Deployment, PVC, Service; reads Secret `keycloak-db` | `oc apply -f` after creating the Secret |
| `instance/keycloak.yaml.tmpl` | `Keycloak/keycloak` with `features.enabled: [spiffe, client-auth-federated]`, service-CA TLS, reencrypt Route at `sso.<domain>` | `scripts/render.sh f \| oc apply -f -` |

The database password and the Keycloak admin password are created by the chapter
with `oc create secret`, not shipped. Already have a Keycloak? Run
`scripts/keycloak-enable-features.sh` instead of the instance manifests.
