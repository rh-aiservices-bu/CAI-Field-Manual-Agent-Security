# openshell-via-pod.sh - run every `openshell` command of this manual inside the CLI pod.
#
#   source scripts/env.sh
#   source scripts/openshell-via-pod.sh      # Pod variant
#
# Defines a shell function named `openshell` that runs the real CLI in the
# openshell-cli Deployment (manifests/a3-openshell/cli-pod.yaml.tmpl), where
# the gateway's client certificate lives. Files you pass with `--file <path>`
# and the local directory of `sandbox upload` are copied into the pod's /work
# first, so the scripts in scripts/ work unchanged. On a workstation with the
# CLI installed and the gateway registered (scripts/openshell-client-bundle.sh)
# skip this file.
openshell() {
  local pod args=() f base
  # The newest Running pod: during a rollout two exist for a moment.
  pod=$(oc get pod -n "$NS" -l app.kubernetes.io/name=openshell-cli --field-selector status.phase=Running --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1:].metadata.name}' 2>/dev/null)
  [ -n "$pod" ] || { echo "openshell-via-pod: no openshell-cli pod in $NS" >&2; return 1; }
  if [ "${1:-}" = sandbox ] && [ "${2:-}" = upload ] && [ -d "${4:-}" ]; then
    base=$(basename "$4")
    # Remove the previous copy first: `oc cp` into an existing directory nests
    # the new one inside it (/work/hermes/hermes), and the stale files win.
    oc exec -n "$NS" "$pod" -- rm -rf "/work/$base" >/dev/null 2>&1
    oc cp "$4" "$NS/$pod:/work/$base" >/dev/null || return 1
    set -- "$1" "$2" "$3" "/work/$base" "${@:5}"
  fi
  while [ $# -gt 0 ]; do
    if [ "$1" = --file ] && [ -f "${2:-}" ]; then
      base=$(basename "$2"); oc cp "$2" "$NS/$pod:/work/$base" >/dev/null || return 1
      args+=(--file "/work/$base"); shift 2
    else args+=("$1"); shift; fi
  done
  # One quoted command string through `sh -c`, not separate arguments: some oc
  # wrappers (WSL->Windows) rewrite arguments that look like local paths, and
  # `--binary /usr/bin/python3` would arrive mangled.
  local cmd; cmd=$(printf '%q ' openshell "${args[@]}")
  oc exec -n "$NS" "$pod" -- sh -c "$cmd"
}
export -f openshell
echo "openshell -> CLI pod in $NS"
