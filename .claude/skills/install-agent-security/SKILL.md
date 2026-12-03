---
name: install-agent-security
description: Install one section of the CAI Field Manual for Agent Security on the user's OpenShift cluster by running the manual's own scripts, stopping at the first failed check. Use when the user asks to install, set up or rebuild the sandbox, user-permissions, identity or provenance section.
---

# Install a section of the Agent Security manual

You are running the manual, not improvising. Everything you need is in this repository.

1. Read `AGENTS.md`. You do not commit, push, build images or write secrets to disk.
2. Confirm the cluster: run `oc whoami --show-server` and show it to the user. If it is not the cluster they named, stop. If `KUBECONFIG` is set in the environment, do not trust it: pass `--kubeconfig` explicitly.
3. `source scripts/env.sh` and `source examples/<example>/env.sh` (default `examples/hermes/env.sh`). Print the table `env.sh` shows. Confirm `MODEL_BASE_URL`, `MODEL_NAME`, `MODEL_API_KEY` are set; for the `user` and `identity` sections also `KC_REALM_ADMIN_PASSWORD` and `OPERATOR_PASSWORD`. Ask for missing ones; never invent them.
4. `scripts/preflight.sh`. Fix or report anything MISSING before going on.
5. `scripts/install.sh --section <sandbox|user|identity|provenance>`. Sections run in that order the first time.
6. When the script stops, report the chapter it named and open `content/agent-security/<section>/<chapter>.md`: its Verification section and issue blocks say what to check. Run only the read-only diagnosis commands from the issue blocks; propose the workaround, do not apply it without the user.
7. Finish with `scripts/verify.sh --section <name>` and report its output verbatim.

Honesty: if a step was skipped or failed, say so with the output. Do not describe something as installed that `verify.sh` did not confirm.
