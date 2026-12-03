#!/usr/bin/env bash
# revoke-and-deny.sh - a role revoked in Keycloak is refused at the gateway on the next call.
#
#   source scripts/env.sh; source examples/hermes/env.sh; source scripts/openshell-via-pod.sh
#   export KC_REALM_ADMIN_PASSWORD=...
#   demo/revoke-and-deny.sh            # DEMO_NO_PAUSE=1 to run without stopping
#
# Needs: the identity section complete (intersection policy enforced, role watch running).
# Status: each step was run by hand on the test cluster; the script as a whole has not.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd); source "$ROOT/demo/_lib.sh"
: "${KC_REALM_ADMIN_PASSWORD:?export KC_REALM_ADMIN_PASSWORD}"
SERVER=${DEMO_SERVER:-telemetry-mcp}; TOOL=${DEMO_TOOL:-get_reservoir_level}
Q="Use your tools: what is the current reservoir level in percent? One sentence."

say "1. The agent reads the plant through the gateway, as the operator, as itself."
ask "$Q"; pause

say "2. Revoke tool:${TOOL} from ${OPERATOR_USER} in Keycloak. Nothing on the agent changes."
"$ROOT/scripts/kc-tool-role.sh" revoke "$SERVER" "$TOOL"; pause

say "3. The role watch notices: re-stamp (cached tokens dropped), agent restarted."
for _ in $(seq 1 12); do oc logs -n "$NS" deploy/role-watch --since=40s 2>/dev/null | grep -q "agent restarted" && break; sleep 5; done
oc logs -n "$NS" deploy/role-watch --since=60s 2>/dev/null | grep -v Found | tail -4; sleep 8; pause

say "4. Ask again (a different request number: identical questions are answered from history)."
ask "$Q"
say "   What the gateway recorded - not what the agent said:"
sleep 3; authorino_decisions 60s 2; actor_lines 60s 1 | sed 's/.*\(tool=[^ ]*\).*\(status=[0-9]*\).*/   \1 \2/'; pause

say "5. Grant it back; the role watch restarts the agent again; the call passes."
"$ROOT/scripts/kc-tool-role.sh" grant "$SERVER" "$TOOL"
for _ in $(seq 1 12); do oc logs -n "$NS" deploy/role-watch --since=40s 2>/dev/null | grep -q "18 roles\|agent restarted" && break; sleep 5; done; sleep 8
ask "$Q"; sleep 3; authorino_decisions 45s 1; actor_lines 45s 1 | sed 's/.*\(tool=[^ ]*\).*\(status=[0-9]*\).*/   \1 \2/'
say "Done. The agent never held a credential; the decision was made where the token was verified."
