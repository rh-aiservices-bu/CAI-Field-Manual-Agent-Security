# SPIRE via Zero Trust Workload Identity Manager

| Path | Creates | Apply |
| --- | --- | --- |
| `operator/` | namespace, OperatorGroup, Subscription (stable-v1, 1.1.3, Manual) | `oc apply -k manifests/c1-spire/operator && scripts/approve-installplans.sh manifests/c1-spire/pins.txt` |
| `instance/01..05` | the five `cluster` CRs, in order: operator config, server, agent, CSI driver, OIDC discovery provider | `for f in manifests/c1-spire/instance/*; do scripts/render.sh $f \| oc apply -f -; done` (wait for Ready between them) |
| `test/svid-test-pod.yaml.tmpl` | a pod that fetches and prints its own SVID | `scripts/render.sh f \| oc apply -f -` |

Variables: `TRUST_DOMAIN`, `SPIRE_CLUSTER_NAME`, `SPIRE_OIDC_HOST`, `SPIRE_STORAGE_CLASS`
(all in `scripts/env.sh`; empty storage class means the cluster default).
