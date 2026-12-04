#!/usr/bin/env bash
# kc-token.sh - an access token for a realm user, by the password grant.
#
#   source scripts/env.sh
#   TOKEN=$(OPERATOR_PASSWORD=... scripts/kc-token.sh)                 # as $OPERATOR_USER
#   TOKEN=$(scripts/kc-token.sh <user> <password> [client-id])         # anyone
#
# Talks to $TOKEN_ENDPOINT (the realm's token URL). Prints only the token; use
# scripts/decode-jwt.sh to read it.
set -euo pipefail
: "${TOKEN_ENDPOINT:?source scripts/env.sh first}"
USER_="${1:-${OPERATOR_USER:?}}"; PASS="${2:-${OPERATOR_PASSWORD:?export OPERATOR_PASSWORD or pass it}}"; CLIENT="${3:-${PUBLIC_CLIENT_ID:-mcp-gateway}}"
resp=$(curl -sk --max-time 30 -X POST "$TOKEN_ENDPOINT" -d grant_type=password -d "client_id=$CLIENT" -d "username=$USER_" --data-urlencode "password=$PASS")
tok=$(printf '%s' "$resp" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("access_token",""))' 2>/dev/null || true)
[ -n "$tok" ] || { echo "no access_token in the reply: $resp" >&2; exit 1; }
printf '%s\n' "$tok"
