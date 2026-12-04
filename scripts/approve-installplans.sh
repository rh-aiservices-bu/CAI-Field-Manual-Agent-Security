#!/usr/bin/env bash
# approve-installplans.sh - approve the InstallPlans for pinned operators, and nothing else.
#
#   scripts/approve-installplans.sh manifests/a1-operators/pins.txt [more pins files...]
#
# Why this exists: every Subscription in this manual uses installPlanApproval:
# Manual, so an unattended catalog refresh cannot re-base the Tech Preview
# APIs the whole setup rests on. The price is that someone has to approve the
# initial InstallPlan. This script approves a plan only when every CSV it
# contains is listed in the pins files - an InstallPlan is not one CSV: RHCL's
# carries five - and refuses, naming the extra CSV, otherwise.
#
# Idempotent: already-approved plans are reported and skipped. Waits up to
# TIMEOUT_SECONDS (default 900) for plans that OLM has not created yet.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: $0 <pins.txt> [pins.txt...]" >&2; exit 2; }
ALLOWED=" $(cat "$@" | grep -vE '^[[:space:]]*(#|$)' | tr '\n' ' ') "
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-900}"
DEADLINE=$(( $(date +%s) + TIMEOUT_SECONDS ))
echo "allowed CSVs:$ALLOWED"

for CSV in $ALLOWED; do
  echo "--- $CSV"
  while true; do
    # name|namespace|approved|["csv-a","csv-b"] - one line per InstallPlan, cluster-wide.
    # EVERY matching plan, not the first: the same operator can be installed in
    # more than one namespace (RHBK is namespace-scoped), and an already-approved
    # plan elsewhere must not be mistaken for the one that still needs approval.
    LINES=$(oc get installplan -A -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.metadata.namespace}{"|"}{.spec.approved}{"|"}{.spec.clusterServiceVersionNames}{"\n"}{end}' 2>/dev/null \
           | grep -F "\"$CSV\"" || true)
    if [ -n "$LINES" ]; then
      while IFS= read -r LINE; do
        [ -n "$LINE" ] || continue
        NAME=${LINE%%|*}; REST=${LINE#*|}; NS=${REST%%|*}; REST=${REST#*|}; APPROVED=${REST%%|*}; CSVS=$(echo "${REST#*|}" | tr -d '[]"' | tr ',' ' ')
        if [ "$APPROVED" = "true" ]; then echo "    $NS/$NAME already approved"; continue; fi
        UNEXPECTED=""
        for c in $CSVS; do case "$ALLOWED" in *" $c "*) ;; *) UNEXPECTED="$UNEXPECTED $c";; esac; done
        if [ -n "$UNEXPECTED" ]; then
          echo "    REFUSING $NS/$NAME: it also contains:$UNEXPECTED" >&2
          echo "    Review them; if intended, add them to the pins file and re-run." >&2
          exit 1
        fi
        echo "    approving $NS/$NAME ($CSVS)"
        oc patch installplan "$NAME" -n "$NS" --type merge -p '{"spec":{"approved":true}}' >/dev/null
      done <<< "$LINES"
      break
    fi
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      echo "    TIMEOUT: no InstallPlan containing $CSV appeared. The pinned startingCSV may no longer exist in the catalog:" >&2
      echo "      oc get packagemanifests -n openshift-marketplace -o json | jq -r '.items[].status.channels[].currentCSV' | grep -i ${CSV%%.*}" >&2
      exit 1
    fi
    sleep 5
  done
done
echo "all pinned InstallPlans approved"
