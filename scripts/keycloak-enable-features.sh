#!/usr/bin/env bash
# keycloak-enable-features.sh - turn on the two Keycloak features the identity section needs.
#
#   scripts/keycloak-enable-features.sh [keycloak-cr-name] [namespace]   # defaults: keycloak keycloak
#
# For a Keycloak that already exists (RHDP-provisioned, another team's). Reads
# spec.features.enabled, exits 0 if `spiffe` and `client-auth-federated` are
# already on, otherwise merges them in and waits for Ready again. Patching
# RESTARTS Keycloak: every realm on it is unavailable for a few minutes.
#
# Realms CREATED before the features were on lack the federated-jwt execution in
# their client authentication flow; scripts/apply-realm-identity.sh handles that
# by copying and rebinding the flow.
set -euo pipefail
NAME="${1:-keycloak}"; NS="${2:-${KC_NAMESPACE:-keycloak}}"
WANT="spiffe client-auth-federated"
HAVE=$(oc get keycloak "$NAME" -n "$NS" -o jsonpath='{.spec.features.enabled[*]}')
echo "enabled now: [${HAVE}]   wanted: [${WANT}]"
MISSING=""; for f in $WANT; do case " $HAVE " in *" $f "*) ;; *) MISSING="$MISSING $f";; esac; done
[ -n "$MISSING" ] || { echo "all features already enabled; nothing to do"; exit 0; }
echo "missing:$MISSING - patching (this restarts Keycloak)"
LIST=$(for f in $HAVE $MISSING; do echo "$f"; done | awk 'NF && !seen[$0]++ {printf "%s\"%s\"", (n++?",":""), $0}')
oc patch keycloak "$NAME" -n "$NS" --type merge -p "{\"spec\":{\"features\":{\"enabled\":[${LIST}]}}}"
sleep 15
for _ in $(seq 1 60); do
  [ "$(oc get keycloak "$NAME" -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')" = True ] && { echo "keycloak/$NAME Ready with features: $(oc get keycloak "$NAME" -n "$NS" -o jsonpath='{.spec.features.enabled[*]}')"; exit 0; }
  sleep 10
done
echo "keycloak/$NAME did not report Ready in 10 minutes" >&2; oc get keycloak "$NAME" -n "$NS" -o jsonpath='{.status.conditions}'; exit 1
