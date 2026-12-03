---
title: "Keycloak"
description: "Install the Red Hat build of Keycloak 26.4 with the two features attested agent identity will need already switched on, or prepare a Keycloak you already run."
weight: 21
---

Install the Red Hat build of Keycloak 26.4 with the two features attested agent identity will need already switched on, or prepare a Keycloak you already run.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Keycloak is an identity server: it knows who the users are, which roles they hold, and it signs tokens that say so. Everything in this section and the next hangs off one Keycloak instance, so it is installed once per cluster, outside any tenant namespace. There are two paths through this page. If you have no Keycloak, the manifests install the Red Hat build (RHBK) with a small PostgreSQL behind it. If you already run one, a script switches on the two features this manual needs and you skip the rest.

Those two features deserve a sentence now, even though nothing uses them until the [identity section]({{< relref "agent-security/agent-identity" >}}). They are `spiffe`, which lets a realm trust a SPIRE server as an identity provider, and `client-auth-federated`, which lets a client prove itself with a signed token instead of a secret. Keycloak adds the matching step to a realm's client authentication flow only when the feature is on *at the moment the realm is created*, and that built-in flow cannot be edited afterwards. Switching them on from day one costs nothing here and saves a workaround later.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Red Hat build of Keycloak | 26.4.18 (`rhbk-operator.v26.4.18-opr.2`, channel `stable-v26.4`) | Pinned because the two preview features were verified on this build. `stable-v26.6` exists and is untested here. |
| PostgreSQL | `registry.redhat.io/rhel9/postgresql-16` | One replica, one PVC. |
| TLS | OpenShift service CA + reencrypt Route | Keycloak serves HTTPS with a service-CA certificate; the Route re-encrypts to it. |
| Validation status | executed from zero 2026-12-03 on a fresh cluster (ngzqj), but in namespace `agentsec-keycloak` with host `sso-agentsec.<domain>`: that cluster also carried an RHDP Keycloak on the default namespace and host | Operator, Secret, PostgreSQL, CR, Service and Route applied in order; `Keycloak/keycloak` reached Ready in 85 seconds with both preview features on. The literal `keycloak` namespace and `sso.<domain>` host in the steps below are therefore still unvalidated; see `docs/backlog.md`. |

## Prerequisites

* [Before You Start]({{< relref "agent-security/before-you-start" >}}) completed (`scripts/env.sh` sourced, `cluster-admin`).
* A default StorageClass (PostgreSQL needs a volume).
* Nothing from the sandbox section. Keycloak is independent of OpenShell and of the MCP Gateway.

## Installation

Pick one path.

### Path A: you already have a Keycloak

Point `scripts/env.sh` at it and switch the features on:

```sh
export KC_HOST=<your Keycloak hostname>      # before sourcing env.sh
export KC_NAMESPACE=<its namespace>          # default: keycloak
source scripts/env.sh
scripts/keycloak-enable-features.sh <keycloak CR name> "$KC_NAMESPACE"
```

The script reads `spec.features.enabled`, exits without touching anything when both features are already there, and otherwise merges them in and waits for the CR to report `Ready` again. Enabling a feature restarts Keycloak: every realm on it is unavailable for a few minutes.

Expected output when the features are already on (what the test cluster showed):

```text
enabled now: [spiffe client-auth-federated]   wanted: [spiffe client-auth-federated]
all features already enabled; nothing to do
```

Expected output when they were not:

```text
enabled now: []   wanted: [spiffe client-auth-federated]
missing: spiffe client-auth-federated - patching (this restarts Keycloak)
keycloak.k8s.keycloak.org/keycloak patched
keycloak/keycloak Ready with features: spiffe client-auth-federated
```

Realms that existed *before* this run lack the `federated-jwt` step in their client authentication flow. That is fine for this section, and the identity section's `scripts/apply-realm-identity.sh` repairs it when the time comes. Skip to [Verification](#verification).

### Path B: install Keycloak

#### Step 1: The operator

```sh
oc apply -k manifests/b1-keycloak/operator
scripts/approve-installplans.sh manifests/b1-keycloak/pins.txt
```

The Subscription pins `startingCSV` and uses `installPlanApproval: Manual`; the approver only approves an InstallPlan whose CSVs are all listed in `pins.txt`.

Expected output:

```text
namespace/keycloak created
operatorgroup.operators.coreos.com/keycloak-og created
subscription.operators.coreos.com/rhbk-operator created
allowed CSVs: rhbk-operator.v26.4.18-opr.2
--- rhbk-operator.v26.4.18-opr.2
    approving keycloak/install-xxxxx (rhbk-operator.v26.4.18-opr.2)
all pinned InstallPlans approved
```

Wait for the CSV:

```sh
oc get csv -n keycloak -w
```

Expected output (eventually):

```text
NAME                           DISPLAY                              VERSION         PHASE
rhbk-operator.v26.4.18-opr.2   Red Hat build of Keycloak Operator   26.4.18-opr.2   Succeeded
```

#### Step 2: The database

The password is generated here and lives only in a Secret; nothing in the repository holds it.

```sh
oc create secret generic keycloak-db -n keycloak \
  --from-literal=username=keycloak \
  --from-literal=database=keycloak \
  --from-literal=password="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)"
oc apply -f manifests/b1-keycloak/instance/postgresql.yaml
oc rollout status deploy/keycloak-pgsql -n keycloak --timeout=300s
```

Expected output:

```text
secret/keycloak-db created
deployment.apps/keycloak-pgsql created
persistentvolumeclaim/keycloak-pgsql-data created
service/keycloak-pgsql created
deployment "keycloak-pgsql" successfully rolled out
```

#### Step 3: Keycloak itself

The template carries the two features, the service-CA TLS wiring and the Route at `sso.<apps domain>`:

```sh
scripts/render.sh manifests/b1-keycloak/instance/keycloak.yaml.tmpl | oc apply -f -
```

Expected output:

```text
keycloak.k8s.keycloak.org/keycloak created
service/keycloak created
route.route.openshift.io/keycloak created
```

The Service is applied together with the CR so that its `service.beta.openshift.io/serving-cert-secret-name` annotation is in place when the operator adopts the Service; the service-CA operator then writes Secret `keycloak-tls`, which the CR names under `http.tlsSecret`. Wait for `Ready`:

```sh
oc wait keycloak/keycloak -n keycloak --for=condition=Ready --timeout=600s
```

The live CR on the test cluster, for comparison with what you just applied (names generalised):

```yaml
spec:
  db:
    database: keycloak
    host: keycloak-pgsql
    passwordSecret: { key: password, name: keycloak-db }
    usernameSecret: { key: username, name: keycloak-db }
    vendor: postgres
  features:
    enabled: [spiffe, client-auth-federated]
  hostname:
    hostname: sso.apps.ocp.<cluster>.example.com
    strict: false
    strictBackchannel: false
  http:
    httpEnabled: false
    tlsSecret: keycloak-tls
  ingress:
    enabled: false
  instances: 1
  transaction:
    xaEnabled: true
```

#### Step 4: The admin password

The operator generates an initial admin user and stores its password in a Secret. You need it only for the Keycloak-wide admin console; the realm chapter creates its own realm admin.

```sh
oc get secret keycloak-initial-admin -n keycloak -o jsonpath='{.data.password}' | base64 -d; echo
```

## Verification

The realm `master` always exists; its discovery document proves Keycloak is up behind the Route and advertises the token-exchange grant the identity section will use:

```sh
source scripts/env.sh
curl -sk "https://${KC_HOST}/realms/master/.well-known/openid-configuration" \
  | jq '{issuer, token_exchange: (.grant_types_supported | index("urn:ietf:params:oauth:grant-type:token-exchange") != null)}'
```

Expected output:

```text
{
  "issuer": "https://sso.apps.ocp.<cluster>.example.com/realms/master",
  "token_exchange": true
}
```

And the features, whichever path you took:

```sh
oc get keycloak keycloak -n "$KC_NAMESPACE" -o jsonpath='{.spec.features.enabled}{"\n"}'
```

Expected output:

```text
["spiffe","client-auth-federated"]
```

> [!NOTE]
> Steps 1 to 4 were run from zero on 2026-12-03, on a cluster whose default `keycloak` namespace and `sso.<domain>` host were already taken by a lab-provisioned Keycloak. They therefore ran against `agentsec-keycloak` and `sso-agentsec.<domain>`, which the five files in `manifests/b1-keycloak/` do not parameterise (they hardcode the namespace; see `docs/backlog.md`). Everything the steps assert was seen - operator, Secret, PostgreSQL, the CR Ready in 85 seconds, both features on - but at those other two names, so the commands as printed below remain untranscribed.

## Next step

[The realm]({{< relref "agent-security/user-permissions/realm" >}}) creates the tenant's realm: one role per tool, a user who holds them, and a token you can read.
