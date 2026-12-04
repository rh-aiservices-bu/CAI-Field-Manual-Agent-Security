#!/usr/bin/env bash
# env.sh - the one place every name in this manual is derived.
#
# Source it, do not run it:
#   source scripts/env.sh            # defaults: TENANT=agentsec
#   TENANT=team-a source scripts/env.sh
#
# Everything the manual's commands and *.yaml.tmpl files substitute comes from
# here, so a reader who changes TENANT once gets a consistent namespace,
# OpenShell release, Keycloak realm, SPIFFE IDs and gateway host everywhere.
# Nothing here is secret. Secrets (MODEL_API_KEY, passwords) are read from the
# environment and never written to disk by these scripts.

set -u

# --- cluster -----------------------------------------------------------------
# The apps domain, derived from the cluster rather than typed, because it is
# part of three public hostnames below.
DOMAIN="${DOMAIN:-$(oc get ingresses.config/cluster -o jsonpath='{.spec.domain}' 2>/dev/null)}"
if [ -z "${DOMAIN}" ]; then
  echo "env.sh: not logged in to a cluster (oc get ingresses.config/cluster failed); set DOMAIN manually" >&2
fi

# --- tenant ------------------------------------------------------------------
# One short, lowercase, DNS-safe word. It prefixes every object this manual
# creates, so two readers can share a cluster without colliding.
TENANT="${TENANT:-agentsec}"
NS="${NS:-${TENANT}-agentops}"

# The OpenShell Helm release. MUST contain "openshell": the vendored chart
# derives cluster-scoped ClusterRole/ClusterRoleBinding names, the Service and
# the sandbox ServiceAccount from the release name, and a fixed name would
# collide with the next tenant. The gateway's ServiceAccount is the release
# name; the sandbox ServiceAccount is "<release>-sandbox". Both appear in the
# SPIFFE IDs below, which is why the release name is identity, not cosmetics.
OPENSHELL_RELEASE="${OPENSHELL_RELEASE:-${TENANT}-openshell}"
case "${OPENSHELL_RELEASE}" in *openshell*) ;; *) echo "env.sh: OPENSHELL_RELEASE must contain 'openshell'" >&2 ;; esac

# --- Keycloak ----------------------------------------------------------------
KC_NAMESPACE="${KC_NAMESPACE:-keycloak}"
KC_HOST="${KC_HOST:-sso.${DOMAIN}}"
REALM="${REALM:-${TENANT}}"
REALM_ISSUER="https://${KC_HOST}/realms/${REALM}"
TOKEN_ENDPOINT="${REALM_ISSUER}/protocol/openid-connect/token"
# Example credentials. The example realm ships these in plaintext on purpose -
# a teaching realm. Change them for anything real.
KC_ADMIN_USER="${KC_ADMIN_USER:-admin}"
OPERATOR_USER="${OPERATOR_USER:-operator}"

# --- SPIFFE / SPIRE ----------------------------------------------------------
# Fixed, deliberately NOT derived from the cluster domain: clusters get
# destroyed and rebuilt, and a trust domain that changed with them would
# invalidate every Keycloak client id and policy predicate each time.
TRUST_DOMAIN="${TRUST_DOMAIN:-agentops.lab}"
SPIRE_NAMESPACE="zero-trust-workload-identity-manager"
SPIRE_CLUSTER_NAME="${SPIRE_CLUSTER_NAME:-${TENANT}}"
# Empty means the cluster default StorageClass.
SPIRE_STORAGE_CLASS="${SPIRE_STORAGE_CLASS:-}"
# Audience used by the SVID test pod and by hand-fetched JWT-SVIDs.
TEST_AUDIENCE="${TEST_AUDIENCE:-agent-security-test}"
# Short on purpose. The operator uses jwtIssuer's host verbatim as the Route
# host, and DNS labels cap at 63 characters.
SPIRE_OIDC_HOST="${SPIRE_OIDC_HOST:-spire-oidc.${DOMAIN}}"
SPIRE_JWT_ISSUER="https://${SPIRE_OIDC_HOST}"
SPIRE_BUNDLE_ENDPOINT="${SPIRE_JWT_ISSUER}/keys"

# The two workload identities on the token path. The agent's SPIFFE ID is also
# the Keycloak client id of the agent client and the exact value the MCP
# Gateway's AuthPolicy compares `azp` against.
BROKER_SPIFFE_ID="spiffe://${TRUST_DOMAIN}/ns/${NS}/sa/${OPENSHELL_RELEASE}"
AGENT_SPIFFE_ID="spiffe://${TRUST_DOMAIN}/ns/${NS}/sa/${OPENSHELL_RELEASE}-sandbox"
BROKER_CLIENT_ID="${BROKER_CLIENT_ID:-delegation-broker}"
# The public client humans get tokens from (realm), and the OpenShell provider
# that holds the operator token behind the token-exchange profile.
PUBLIC_CLIENT_ID="${PUBLIC_CLIENT_ID:-mcp-gateway}"
MCP_PROVIDER="${MCP_PROVIDER:-mcp}"

# --- MCP Gateway -------------------------------------------------------------
GATEWAY_NAME="${GATEWAY_NAME:-mcp-gateway}"
GATEWAY_CLASS="${GATEWAY_CLASS:-data-science-gateway-class}"
# The Service the Gateway API controller creates for the Envoy pod. This is
# the host the sandbox dials, the host in the provider profile, and the
# audience the agent client's mapper puts in the exchanged token.
MCP_GATEWAY_HOST="${GATEWAY_NAME}-${GATEWAY_CLASS}.${NS}.svc.cluster.local"
MCP_GATEWAY_URL="http://${MCP_GATEWAY_HOST}:8080/mcp"

# --- OpenShell ---------------------------------------------------------------
OPENSHELL_VERSION="${OPENSHELL_VERSION:-0.0.116}"
OPENSHELL_GATEWAY_URL="https://${OPENSHELL_RELEASE}.${NS}.svc.cluster.local:8080"
# No default on purpose: the example (examples/<name>/env.sh) names its sandbox,
# and a default here would silently win over it.
SANDBOX_NAME="${SANDBOX_NAME:-}"
# The agent image and the CLI image are example-specific; the worked example
# sets them in examples/<name>/env.sh, sourced after this file.
AGENT_IMAGE="${AGENT_IMAGE:-}"
OPENSHELL_CLI_IMAGE="${OPENSHELL_CLI_IMAGE:-}"

# --- model (the only external input) -----------------------------------------
MODEL_BASE_URL="${MODEL_BASE_URL:-}"
MODEL_NAME="${MODEL_NAME:-}"
# The model host alone, for the provider profile and the sandbox network rule.
MODEL_HOST="${MODEL_BASE_URL#*://}"; MODEL_HOST="${MODEL_HOST%%/*}"; MODEL_HOST="${MODEL_HOST%%:*}"
# MODEL_API_KEY is read by the scripts that need it and never echoed.
# The OpenShell provider that holds the model key (profile id: model-endpoint).
MODEL_PROVIDER="${MODEL_PROVIDER:-model}"

# --- MLflow (RHOAI) ----------------------------------------------------------
MLFLOW_NAMESPACE="${MLFLOW_NAMESPACE:-redhat-ods-applications}"
MLFLOW_HOST="mlflow.${MLFLOW_NAMESPACE}.svc.cluster.local"
MLFLOW_API_URL="https://${MLFLOW_HOST}:8443"
# Where the sandbox posts spans (manifests/a6-tracing): plain HTTP, in-namespace.
MLFLOW_RELAY_URL="http://mlflow-relay.${NS}.svc.cluster.local:8788/v1/traces"
MLFLOW_EXPERIMENT="${MLFLOW_EXPERIMENT:-${TENANT}}"

# Every variable the *.yaml.tmpl files may use. scripts/render.sh substitutes
# exactly these and nothing else, so a $VAR inside an inline shell script in a
# template survives rendering.
AS_VARS=(DOMAIN TENANT NS OPENSHELL_RELEASE KC_NAMESPACE KC_HOST REALM REALM_ISSUER TOKEN_ENDPOINT KC_ADMIN_USER OPERATOR_USER TRUST_DOMAIN SPIRE_NAMESPACE SPIRE_CLUSTER_NAME SPIRE_STORAGE_CLASS TEST_AUDIENCE SPIRE_OIDC_HOST SPIRE_JWT_ISSUER SPIRE_BUNDLE_ENDPOINT BROKER_SPIFFE_ID AGENT_SPIFFE_ID BROKER_CLIENT_ID PUBLIC_CLIENT_ID MCP_PROVIDER GATEWAY_NAME GATEWAY_CLASS MCP_GATEWAY_HOST MCP_GATEWAY_URL OPENSHELL_VERSION OPENSHELL_GATEWAY_URL SANDBOX_NAME AGENT_IMAGE OPENSHELL_CLI_IMAGE MODEL_BASE_URL MODEL_NAME MODEL_HOST MODEL_PROVIDER MLFLOW_NAMESPACE MLFLOW_HOST MLFLOW_API_URL MLFLOW_RELAY_URL MLFLOW_EXPERIMENT)
export "${AS_VARS[@]}"
ENV_SUBST_VARS=$(printf '${%s} ' "${AS_VARS[@]}")
export ENV_SUBST_VARS

# Print the table when sourced interactively (silence with ENV_QUIET=1).
if [ -z "${ENV_QUIET:-}" ]; then
  printf '%-22s %s\n' \
    DOMAIN "$DOMAIN" TENANT "$TENANT" NS "$NS" OPENSHELL_RELEASE "$OPENSHELL_RELEASE" \
    KC_HOST "$KC_HOST" REALM "$REALM" TRUST_DOMAIN "$TRUST_DOMAIN" SPIRE_OIDC_HOST "$SPIRE_OIDC_HOST" \
    BROKER_SPIFFE_ID "$BROKER_SPIFFE_ID" AGENT_SPIFFE_ID "$AGENT_SPIFFE_ID" \
    MCP_GATEWAY_HOST "$MCP_GATEWAY_HOST" OPENSHELL_GATEWAY_URL "$OPENSHELL_GATEWAY_URL" \
    MODEL_BASE_URL "${MODEL_BASE_URL:-<unset>}" MODEL_NAME "${MODEL_NAME:-<unset>}" \
    SANDBOX_NAME "${SANDBOX_NAME:-<unset - source an examples/*/env.sh>}" AGENT_IMAGE "${AGENT_IMAGE:-<unset - source an examples/*/env.sh>}"
fi
