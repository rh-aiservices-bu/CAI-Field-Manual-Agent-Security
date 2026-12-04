#!/usr/bin/env bash
# kc-tool-role.sh - grant, revoke or list a user's tool roles in the realm, from the command line.
#
#   source scripts/env.sh; export KC_REALM_ADMIN_PASSWORD=...
#   scripts/kc-tool-role.sh list   [user]                       # default: $OPERATOR_USER
#   scripts/kc-tool-role.sh revoke <server> <tool> [user]       # e.g. revoke control-mcp emergency_shutdown
#   scripts/kc-tool-role.sh grant  <server> <tool> [user]
#
# The same thing the realm admin console does under Users > Role mapping; a
# command so the chapters can show a revoke and its effect side by side. The
# role is tool:<tool> on client <ns>/<server>.
set -euo pipefail
: "${REALM:?source scripts/env.sh first}" "${KC_HOST:?}" "${NS:?}" "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}"
ACTION=${1:?list|grant|revoke}; KC="https://${KC_HOST}"; R="${KC}/admin/realms/${REALM}"
TOKEN=$(curl -sk --max-time 30 -X POST "${KC}/realms/${REALM}/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli -d username=admin --data-urlencode "password=${KC_REALM_ADMIN_PASSWORD}" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))')
[ -n "$TOKEN" ] || { echo "could not authenticate to ${REALM} as admin" >&2; exit 1; }
api() { curl -sk --max-time 30 -H "Authorization: Bearer ${TOKEN}" -H 'Content-Type: application/json' "$@"; }
uid() { api "${R}/users?username=$1&exact=true" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(r[0]["id"] if r else "")'; }
case "$ACTION" in
  list)
    U=$(uid "${2:-$OPERATOR_USER}"); [ -n "$U" ] || { echo "no such user" >&2; exit 1; }
    api "${R}/users/${U}/role-mappings" | python3 -c '
import json,sys; d=json.load(sys.stdin)
for c,m in sorted(d.get("clientMappings",{}).items()):
    roles=sorted(r["name"] for r in m.get("mappings",[]) if r["name"].startswith("tool:"))
    if roles: print(c); [print("  "+r) for r in roles]' ;;
  grant|revoke)
    SERVER=${2:?server}; TOOL=${3:?tool}; U=$(uid "${4:-$OPERATOR_USER}"); [ -n "$U" ] || { echo "no such user" >&2; exit 1; }
    CID=$(api "${R}/clients?clientId=$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=""))' "${NS}/${SERVER}")" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(r[0]["id"] if r else "")')
    [ -n "$CID" ] || { echo "no client ${NS}/${SERVER} in ${REALM}" >&2; exit 1; }
    ROLE=$(api "${R}/clients/${CID}/roles/$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=""))' "tool:${TOOL}")" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(json.dumps([{"id":d["id"],"name":d["name"]}]))')
    M=POST; [ "$ACTION" = revoke ] && M=DELETE
    code=$(api -o /dev/null -w '%{http_code}' -X $M "${R}/users/${U}/role-mappings/clients/${CID}" -d "$ROLE")
    [ "$code" = 204 ] && echo "${ACTION}: tool:${TOOL} on ${NS}/${SERVER} for ${4:-$OPERATOR_USER} ($(date -u +%H:%M:%SZ))" || { echo "${ACTION} failed (HTTP $code)" >&2; exit 1; } ;;
  *) echo "usage: $0 list|grant|revoke ..." >&2; exit 2;;
esac
