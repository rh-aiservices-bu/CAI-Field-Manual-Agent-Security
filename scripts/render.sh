#!/usr/bin/env bash
# render.sh - render a *.yaml.tmpl with the manual's variables, and ONLY those.
#   source scripts/env.sh [; source examples/<name>/env.sh]
#   scripts/render.sh manifests/a3-openshell/cli-pod.yaml.tmpl | oc apply -f -
# Plain `envsubst` with no list substitutes every $VAR in the file, including
# $HOME and $XDG_CONFIG_HOME inside a pod's inline shell script (measured: the
# CLI pod tried to mkdir /openshell). This passes the exact list env.sh exports.
set -euo pipefail
: "${ENV_SUBST_VARS:?source scripts/env.sh first}"
envsubst "$ENV_SUBST_VARS" < "${1:?usage: $0 <file.yaml.tmpl>}"
