#!/usr/bin/env bash
# mcp-call.sh - a one-file MCP client: initialize, list tools, optionally call one.
#
#   scripts/mcp-call.sh [-t TOKEN] [-u URL] list
#   scripts/mcp-call.sh [-t TOKEN] [-u URL] call <tool> ['{"json":"args"}']
#   scripts/mcp-call.sh [-t TOKEN] [-u URL] status           # HTTP code of an unauthenticated initialize
#
# URL defaults to $MCP_GATEWAY_URL (scripts/env.sh). Run it from a pod in the
# namespace (oc exec deploy/openshell-cli ...), or port-forward the gateway
# Service to localhost:8080 first. Shows the HTTP status and body of every
# step, because the status IS the lesson: 200 with no token in the sandbox
# section, 401 once the gate exists, 403 for a tool the token lacks.
set -euo pipefail
TOKEN="" URL="${MCP_GATEWAY_URL:-}"
while getopts "t:u:" o; do case $o in t) TOKEN=$OPTARG;; u) URL=$OPTARG;; *) exit 2;; esac; done; shift $((OPTIND-1))
: "${URL:?no URL: source scripts/env.sh or pass -u}"
CMD=${1:-list}
auth=(); [ -n "$TOKEN" ] && auth=(-H "authorization: Bearer $TOKEN")
hdr=(-H 'content-type: application/json' -H 'accept: application/json, text/event-stream')
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"mcp-call","version":"1"}}}'
body() { sed -n 's/^data: *//p' | head -1; }   # SSE or plain JSON

if [ "$CMD" = status ]; then
  curl -s -o /dev/null -w '%{http_code}\n' -m 10 -X POST "${hdr[@]}" "${auth[@]}" --data "$INIT" "$URL"; exit 0
fi
resp=$(curl -s -m 15 -D - -X POST "${hdr[@]}" "${auth[@]}" --data "$INIT" "$URL")
code=$(printf '%s' "$resp" | head -1 | awk '{print $2}')
sid=$(printf '%s' "$resp" | tr -d '\r' | sed -n 's/^[Mm]cp-[Ss]ession-[Ii]d: *//p')
echo "initialize -> HTTP $code"
if [ "$code" != 200 ]; then printf '%s\n' "$resp" | sed -n '/^\r\?$/,$p' | head -5; exit 1; fi
sess=(); [ -n "$sid" ] && sess=(-H "mcp-session-id: $sid")
curl -s -m 10 -o /dev/null -X POST "${hdr[@]}" "${auth[@]}" "${sess[@]}" --data '{"jsonrpc":"2.0","method":"notifications/initialized"}' "$URL"
case "$CMD" in
  list)
    out=$(curl -s -m 15 -w '\n%{http_code}' -X POST "${hdr[@]}" "${auth[@]}" "${sess[@]}" --data '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' "$URL")
    echo "tools/list -> HTTP $(printf '%s' "$out" | tail -1)"
    printf '%s\n' "$out" | sed '$d' | body | python3 -c 'import sys,json; d=json.load(sys.stdin); ts=d.get("result",{}).get("tools",[]); print(f"{len(ts)} tools"); [print(" ", t["name"]) for t in ts]' 2>/dev/null || printf '%s\n' "$out" | sed '$d' | body ;;
  call)
    TOOL=${2:?tool name}; ARGS=${3:-'{}'}
    out=$(curl -s -m 60 -w '\n%{http_code}' -X POST "${hdr[@]}" "${auth[@]}" "${sess[@]}" \
      --data "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"$TOOL\",\"arguments\":$ARGS}}" "$URL")
    echo "tools/call $TOOL -> HTTP $(printf '%s' "$out" | tail -1)"
    printf '%s\n' "$out" | sed '$d' | body ;;
  *) echo "unknown command $CMD" >&2; exit 2;;
esac
