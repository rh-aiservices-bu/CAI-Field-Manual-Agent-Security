# Shared helpers for the demos. Sourced, not run.
: "${NS:?source scripts/env.sh first}" "${SANDBOX_NAME:?source examples/<name>/env.sh first}"
command -v openshell >/dev/null 2>&1 || { echo "openshell not available: source scripts/openshell-via-pod.sh or install the CLI" >&2; exit 1; }
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
pause() { [ -n "${DEMO_NO_PAUSE:-}" ] || read -r -p "  [enter] "; }
# ask "<question>": one fresh session per question (Hermes derives a session from an
# identical first message and may answer from history), and a request number so the
# text differs every time.
ask() {
  local n=$RANDOM
  openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c "curl -s -m 240 -X POST http://127.0.0.1:${AGENT_PORT:-8080}/v1/chat/completions -H 'content-type: application/json' -H 'X-Hermes-Session-Id: demo-$n' -d '{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"$1 (request $n)\"}]}' | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d[\"choices\"][0][\"message\"][\"content\"])'"
}
# The gateway's own records, never the agent's sentence.
authorino_decisions() { oc logs -n kuadrant-system deploy/authorino --since="${1:-90s}" 2>/dev/null | grep '"outgoing authorization response"' | python3 -c 'import sys,json
for l in sys.stdin:
    try: d=json.loads(l); print("  ", d["ts"], "authorized="+str(d.get("authorized")), d.get("response"))
    except Exception: pass' | tail -"${2:-3}"; }
actor_lines() { for p in $(oc get pods -n "$NS" -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME" -o name); do oc logs -n "$NS" "$p" --since="${1:-90s}" 2>/dev/null | grep '^AGENT-ACTOR' | grep 'tools/call' | tail -"${2:-1}"; done; }
