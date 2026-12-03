---
name: verify-guide
description: Verify an installed section of the CAI Field Manual for Agent Security against the chapters' checks and diagnose failures read-only. Use when the user asks whether the setup works, what is broken, or to check the agent security stack.
---

# Verify the Agent Security manual's setup

Read-only. You change nothing on the cluster.

1. Read `AGENTS.md`. Confirm the cluster with `oc whoami --show-server`; pass `--kubeconfig` explicitly if the user named a kubeconfig.
2. `source scripts/env.sh` (and the example's `env.sh`).
3. `scripts/verify.sh [--section <name>]`. Report every line as printed.
4. For each failed check, find the chapter it belongs to under `content/agent-security/` and run the `### Diagnosis` commands of its issue blocks, in order. Also look where the triage order in `content/agent-security/troubleshooting.md` says to look first: the sandbox audit log (`openshell logs <sandbox> --source sandbox`), Authorino's decisions, the gateway's `AGENT-ACTOR` access log, the role watch log, Keycloak.
5. Report: the check, what the diagnosis showed, which issue block matches, and the workaround the chapter proposes. Do not apply workarounds.

Never state that a denial happened or did not happen from the agent's own words; quote Authorino's decision or the gateway's status code.
