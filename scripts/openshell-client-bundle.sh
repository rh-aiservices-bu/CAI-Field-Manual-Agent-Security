#!/usr/bin/env bash
# openshell-client-bundle.sh - register the gateway with the CLI on your WORKSTATION.
#
#   source scripts/env.sh
#   oc port-forward -n "$NS" svc/"$OPENSHELL_RELEASE" 8080:8080 &   # in another terminal
#   scripts/openshell-client-bundle.sh
#
# The CLI authenticates to the gateway with the client certificate the chart
# generated (Secret openshell-client-tls) and has no flag for certificate
# paths: it reads ~/.config/openshell/gateways/<name>/mtls/{ca.crt,tls.crt,tls.key}.
# This copies the three files there for the gateway name "openshell" and runs
# `gateway add`. In the Pod variant the CLI pod does the same at start-up.
#
# Workstation status: the port-forward path is UNTESTED for `sandbox create` and
# `sandbox upload`, which open an ssh tunnel through the gateway. The Pod
# variant is the verified one.
set -euo pipefail
: "${NS:?source scripts/env.sh first}"
GW_NAME="${GW_NAME:-openshell}"
URL="${1:-https://localhost:8080}"
DIR="${XDG_CONFIG_HOME:-$HOME/.config}/openshell/gateways/${GW_NAME}/mtls"
mkdir -p "$DIR"; chmod 700 "$DIR"
for k in ca.crt tls.crt tls.key; do
  oc get secret openshell-client-tls -n "$NS" -o "jsonpath={.data.${k//./\\.}}" | base64 -d > "$DIR/$k"
done
chmod 600 "$DIR"/*
echo "client certificate written to $DIR"
openshell gateway add "$URL" --local --name "$GW_NAME" 2>/dev/null || true
openshell gateway select "$GW_NAME"
openshell sandbox list
