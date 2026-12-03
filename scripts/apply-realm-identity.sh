#!/usr/bin/env bash
# apply-realm-identity.sh - add the agent's identity to an EXISTING realm, through the admin REST API.
#
#   source scripts/env.sh
#   export KC_REALM_ADMIN_PASSWORD=...
#   scripts/apply-realm-identity.sh
#
# A KeycloakRealmImport applies once, so this delta cannot ride on the realm
# template; it is applied live instead. Idempotent: re-running reports what
# exists and changes nothing. Creates, in realm $REALM:
#
#   idp "spiffe"               SPIRE as an identity provider (trust domain + bundle endpoint)
#   flow clients-federated     a copy of the built-in `clients` flow with the federated-jwt
#                              authenticator, bound as the realm's client authentication flow
#   client $BROKER_CLIENT_ID   the OpenShell gateway, authenticated by its JWT-SVID
#   client $AGENT_SPIFFE_ID    the sandbox, authenticated by ITS JWT-SVID; fullScopeAllowed=false
#   mappers                    audience and preferred_username on the three clients involved
#   scopes tool-<name>         one per tool role in the realm, mapped to its role and attached to
#                              the agent client as DEFAULT scopes (the agent's delegable set)
#
# Requires the Keycloak CR to have features spiffe and client-auth-federated.
set -euo pipefail
: "${REALM:?source scripts/env.sh first}" "${KC_HOST:?}" "${NS:?}" "${TRUST_DOMAIN:?}" "${SPIRE_BUNDLE_ENDPOINT:?}"
: "${BROKER_SPIFFE_ID:?}" "${AGENT_SPIFFE_ID:?}" "${BROKER_CLIENT_ID:?}" "${MCP_GATEWAY_URL:?}"
: "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}"
PUBLIC_CLIENT_ID="${PUBLIC_CLIENT_ID:-mcp-gateway}"; IDP_ALIAS="${IDP_ALIAS:-spiffe}"; FLOW="${FLOW_ALIAS:-clients-federated}"
PER_TOOL_SCOPES="${PER_TOOL_SCOPES:-true}"
KC="https://${KC_HOST}"; R="${KC}/admin/realms/${REALM}"
say() { printf '  %s\n' "$*"; }

TOKEN=$(curl -sk --max-time 30 -X POST "${KC}/realms/${REALM}/protocol/openid-connect/token" \
  -d grant_type=password -d client_id=admin-cli -d username=admin --data-urlencode "password=${KC_REALM_ADMIN_PASSWORD}" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))')
[ -n "$TOKEN" ] || { echo "could not authenticate to ${REALM} as admin" >&2; exit 1; }
api() { curl -sk --max-time 30 -H "Authorization: Bearer ${TOKEN}" "$@"; }
post() { # post <url> <json> -> http code
  curl -sk --max-time 30 -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer ${TOKEN}" -H 'Content-Type: application/json' "$1" -d "$2"; }
put() { curl -sk --max-time 30 -o /dev/null -w '%{http_code}' -X PUT -H "Authorization: Bearer ${TOKEN}" -H 'Content-Type: application/json' "$1" -d "$2"; }
client_uuid() { api "${R}/clients?clientId=$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1")" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(r[0]["id"] if r else "")'; }
add_mapper() { # add_mapper <client-uuid> <name> <json>
  if api "${R}/clients/$1/protocol-mappers/models" | python3 -c "import json,sys; sys.exit(0 if any(m['name']=='$2' for m in json.load(sys.stdin)) else 1)"; then say "mapper $2: already present"; return; fi
  code=$(post "${R}/clients/$1/protocol-mappers/models" "$3"); [ "$code" = 201 ] && say "mapper $2: created" || { echo "mapper $2: FAILED (HTTP $code)" >&2; exit 1; }; }
aud_mapper() { printf '{"name":"%s","protocol":"openid-connect","protocolMapper":"oidc-audience-mapper","config":{"%s":"%s","access.token.claim":"true","introspection.token.claim":"true","id.token.claim":"false"}}' "$1" "$2" "$3"; }
USERNAME_MAPPER='{"name":"preferred-username","protocol":"openid-connect","protocolMapper":"oidc-usermodel-property-mapper","config":{"user.attribute":"username","claim.name":"preferred_username","jsonType.label":"String","access.token.claim":"true","id.token.claim":"true","introspection.token.claim":"true","userinfo.token.claim":"true"}}'

echo "realm ${REALM} on ${KC}"
# 1. SPIRE as an identity provider. The trust domain goes in `issuer`, NOT
#    `trustDomain`: SpiffeIdentityProviderConfig reads IdentityProviderModel.ISSUER.
if api "${R}/identity-provider/instances/${IDP_ALIAS}" | grep -q '"alias"'; then say "idp ${IDP_ALIAS}: already present"; else
  code=$(post "${R}/identity-provider/instances" "{\"alias\":\"${IDP_ALIAS}\",\"providerId\":\"spiffe\",\"enabled\":true,\"config\":{\"issuer\":\"spiffe://${TRUST_DOMAIN}\",\"bundleEndpoint\":\"${SPIRE_BUNDLE_ENDPOINT}\"}}")
  [ "$code" = 201 ] && say "idp ${IDP_ALIAS}: created (spiffe://${TRUST_DOMAIN}, ${SPIRE_BUNDLE_ENDPOINT})" || { echo "idp: FAILED (HTTP $code) - is the spiffe feature enabled on the Keycloak CR?" >&2; exit 1; }
fi
# 2. The client authentication flow. A realm created with client-auth-federated
#    ON already has federated-jwt in its built-in `clients` flow; one created
#    before does not, and built-in flows cannot be edited ("It is illegal to add
#    execution to a built in flow"). So: copy, extend the copy, bind the copy.
if api "${R}/authentication/flows" | python3 -c "import json,sys; sys.exit(0 if any(f['alias']=='${FLOW}' for f in json.load(sys.stdin)) else 1)"; then say "flow ${FLOW}: already present"; else
  code=$(post "${R}/authentication/flows/clients/copy" "{\"newName\":\"${FLOW}\"}"); [ "$code" = 201 ] && say "flow ${FLOW}: copied from clients" || { echo "flow copy: FAILED (HTTP $code)" >&2; exit 1; }
fi
EXEC=$(api "${R}/authentication/flows/${FLOW}/executions" | python3 -c 'import json,sys; print(json.dumps(next((e for e in json.load(sys.stdin) if e.get("providerId")=="federated-jwt"), {})))')
if [ "$EXEC" = '{}' ]; then
  code=$(post "${R}/authentication/flows/${FLOW}/executions/execution" '{"provider":"federated-jwt"}'); [ "$code" = 201 ] && say "execution federated-jwt: added" || { echo "execution: FAILED (HTTP $code) - is client-auth-federated enabled?" >&2; exit 1; }
  EXEC=$(api "${R}/authentication/flows/${FLOW}/executions" | python3 -c 'import json,sys; print(json.dumps(next(e for e in json.load(sys.stdin) if e.get("providerId")=="federated-jwt")))')
fi
code=$(put "${R}/authentication/flows/${FLOW}/executions" "$(printf '%s' "$EXEC" | python3 -c 'import json,sys; e=json.load(sys.stdin); e["requirement"]="ALTERNATIVE"; print(json.dumps(e))')")
[ "$code" = 204 ] && say "execution federated-jwt: ALTERNATIVE" || { echo "execution requirement: FAILED (HTTP $code)" >&2; exit 1; }
code=$(put "${R}" "{\"realm\":\"${REALM}\",\"clientAuthenticationFlow\":\"${FLOW}\"}"); [ "$code" = 204 ] && say "realm clientAuthenticationFlow: ${FLOW}" || { echo "flow binding: FAILED (HTTP $code)" >&2; exit 1; }

# 3. The delegation broker: the OpenShell gateway, proving itself with its SVID.
PUB_UUID=$(client_uuid "$PUBLIC_CLIENT_ID"); [ -n "$PUB_UUID" ] || { echo "client ${PUBLIC_CLIENT_ID} not found in ${REALM}; apply the realm first" >&2; exit 1; }
BROKER_UUID=$(client_uuid "$BROKER_CLIENT_ID")
if [ -n "$BROKER_UUID" ]; then say "client ${BROKER_CLIENT_ID}: already present"; else
  code=$(post "${R}/clients" "{\"clientId\":\"${BROKER_CLIENT_ID}\",\"name\":\"Delegation broker\",\"description\":\"The OpenShell gateway, authenticated by its SPIRE-issued JWT-SVID. Exchanges a stored user token for an intermediate token addressed to one sandbox.\",\"enabled\":true,\"publicClient\":false,\"serviceAccountsEnabled\":false,\"directAccessGrantsEnabled\":false,\"standardFlowEnabled\":false,\"implicitFlowEnabled\":false,\"fullScopeAllowed\":true,\"protocol\":\"openid-connect\",\"clientAuthenticatorType\":\"federated-jwt\",\"defaultClientScopes\":[\"roles\",\"groups\"],\"attributes\":{\"standard.token.exchange.enabled\":\"true\",\"jwt.credential.issuer\":\"${IDP_ALIAS}\",\"jwt.credential.sub\":\"${BROKER_SPIFFE_ID}\"}}")
  [ "$code" = 201 ] && say "client ${BROKER_CLIENT_ID}: created <- ${BROKER_SPIFFE_ID}" || { echo "broker client: FAILED (HTTP $code)" >&2; exit 1; }
  BROKER_UUID=$(client_uuid "$BROKER_CLIENT_ID")
fi
# RFC 8693: the requesting client must be in the subject token's aud.
add_mapper "$PUB_UUID" "aud-${BROKER_CLIENT_ID}" "$(aud_mapper "aud-${BROKER_CLIENT_ID}" included.client.audience "$BROKER_CLIENT_ID")"
add_mapper "$PUB_UUID" "preferred-username" "$USERNAME_MAPPER"

# 4. The agent client. Its clientId IS the sandbox's SPIFFE ID: OpenShell sets
#    the intermediate token's audience to the supervisor's SVID subject and
#    Keycloak resolves the final exchange's client from it. fullScopeAllowed
#    false: the baseline is ZERO roles; the tool-* default scopes below are the
#    only source, intersected with what the operator holds.
AGENT_UUID=$(client_uuid "$AGENT_SPIFFE_ID")
if [ -n "$AGENT_UUID" ]; then say "client ${AGENT_SPIFFE_ID}: already present"; else
  code=$(post "${R}/clients" "{\"clientId\":\"${AGENT_SPIFFE_ID}\",\"name\":\"Agent (attested)\",\"description\":\"The sandbox supervisor, authenticated by its SPIRE-issued JWT-SVID. Signs the final token exchange, so its id is the azp the gateway sees.\",\"enabled\":true,\"publicClient\":false,\"serviceAccountsEnabled\":false,\"directAccessGrantsEnabled\":false,\"standardFlowEnabled\":false,\"implicitFlowEnabled\":false,\"fullScopeAllowed\":false,\"protocol\":\"openid-connect\",\"clientAuthenticatorType\":\"federated-jwt\",\"defaultClientScopes\":[\"roles\",\"groups\"],\"attributes\":{\"standard.token.exchange.enabled\":\"true\",\"jwt.credential.issuer\":\"${IDP_ALIAS}\",\"jwt.credential.sub\":\"${AGENT_SPIFFE_ID}\"}}")
  [ "$code" = 201 ] && say "client ${AGENT_SPIFFE_ID}: created" || { echo "agent client: FAILED (HTTP $code)" >&2; exit 1; }
  AGENT_UUID=$(client_uuid "$AGENT_SPIFFE_ID")
fi
# Mappers are per client and the final token is issued FOR the agent client.
add_mapper "$AGENT_UUID" "aud-mcp-gateway-resource" "$(aud_mapper aud-mcp-gateway-resource included.custom.audience "$MCP_GATEWAY_URL")"
add_mapper "$AGENT_UUID" "preferred-username" "$USERNAME_MAPPER"
# The broker's intermediate exchange asks for audience=<agent>; Keycloak checks the issued token carries it.
add_mapper "$BROKER_UUID" "aud-agent" "$(aud_mapper aud-agent included.client.audience "$AGENT_SPIFFE_ID")"

# 5. One client scope per tool role, mapped to that role, attached to the agent
#    client as DEFAULT. Read back from the realm so it cannot drift from the
#    roles that exist. DEFAULT because OpenShell's token_grant cannot request
#    scopes per call; optional scopes would yield tokens with zero roles.
if [ "$PER_TOOL_SCOPES" = true ]; then
  created=0; existing=0
  for mcp in $(api "${R}/clients" | python3 -c "import json,sys;print(' '.join(c['id'] for c in json.load(sys.stdin) if c['clientId'].startswith('${NS}/')))"); do
    for role in $(api "${R}/clients/${mcp}/roles" | python3 -c "import json,sys;print(' '.join(r['name'] for r in json.load(sys.stdin) if r['name'].startswith('tool:')))"); do
      tool=${role#tool:}; scope="tool-${tool}"
      sid=$(api "${R}/client-scopes" | python3 -c "import json,sys;print(next((c['id'] for c in json.load(sys.stdin) if c['name']=='${scope}'),''))")
      if [ -z "$sid" ]; then
        code=$(post "${R}/client-scopes" "{\"name\":\"${scope}\",\"description\":\"Permission to call ${tool}\",\"protocol\":\"openid-connect\",\"attributes\":{\"include.in.token.scope\":\"true\",\"display.on.consent.screen\":\"false\"}}")
        [ "$code" = 201 ] || { echo "scope ${scope}: FAILED (HTTP $code)" >&2; exit 1; }
        sid=$(api "${R}/client-scopes" | python3 -c "import json,sys;print(next(c['id'] for c in json.load(sys.stdin) if c['name']=='${scope}'))"); created=$((created+1))
      else existing=$((existing+1)); fi
      rolejson=$(api "${R}/clients/${mcp}/roles/$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=""))' "$role")" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(json.dumps([{"id":d["id"],"name":d["name"]}]))')
      curl -sk --max-time 30 -o /dev/null -X POST -H "Authorization: Bearer ${TOKEN}" -H 'Content-Type: application/json' "${R}/client-scopes/${sid}/scope-mappings/clients/${mcp}" -d "$rolejson"
      curl -sk --max-time 30 -o /dev/null -X PUT -H "Authorization: Bearer ${TOKEN}" "${R}/clients/${AGENT_UUID}/default-client-scopes/${sid}"
    done
  done
  say "per-tool scopes: ${created} created, ${existing} already present (all attached to the agent client as default)"
fi
echo "done. The agent client's id is the azp the gateway will see: ${AGENT_SPIFFE_ID}"
