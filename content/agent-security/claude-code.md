---
title: "AI-Assisted Installation and Verification"
description: "Skills under `.claude/skills/` that let an AI coding tool follow this manual, and the rules it works under."
weight: 120
---

Skills under `.claude/skills/` that let an AI coding tool follow this manual, and the rules it works under.

## What this is, in plain words

The manual is written to be read by an agent as well as a person: every step is a command with its expected output, every name comes from one file, and nothing depends on reading a screen. Two skills package that for Claude Code or a similar tool: one installs a section the way the chapters do, one verifies and reports. Both are thin; the knowledge is in the chapters and the scripts, and the skills tell the agent where it is and what it must not do.

## The contract: AGENTS.md

`AGENTS.md` at the repository root is the agreement an assistant works under. The parts that matter most when the assistant touches a cluster rather than the prose:

* **Never commit or push.** The repository owner does. The assistant stages and shows diffs.
* **No secrets in the tree.** Keys and passwords come from the environment at run time.
* **Honesty markers stay.** "Untested", "not yet executed" and "experimental" are removed only when the thing was run.
* **One cluster, deliberately.** Point every `oc` at the intended kubeconfig explicitly. Some `oc` wrappers ignore `KUBECONFIG` in the environment; a shim script that passes `--kubeconfig` and is first on `PATH` is the safe pattern this manual was written with. Check `oc whoami --show-server` before every write.

## The two skills

| Skill | Runs | Reports |
| --- | --- | --- |
| `install-agent-security` | `scripts/preflight.sh`, then `scripts/install.sh --section <name>` for the section asked for, stopping where the script stops | the chapter reached, the check that failed, the chapter's Verification section to continue from |
| `verify-guide` | `scripts/verify.sh [--section <name>]` and, for failures, the read-only diagnosis commands from the relevant chapter's issue blocks | one line per check, then the diagnosis for each failure |

Both read `scripts/env.sh` first and refuse to run if `oc whoami --show-server` does not match the cluster the user named.

## Using them

```text
/install-agent-security sandbox
/verify-guide identity
```

The skills are Markdown files under `.claude/skills/<name>/SKILL.md`; any tool that understands that layout can use them. They are deliberately short: if you find yourself adding knowledge to a skill, it belongs in a chapter.

## Working on the manual itself

The publication gate is the only test: the production build must print no warnings (the exact command is in `AGENTS.md`). Diagrams are generated from `scripts/diagrams/gen_*.py`; edit the generator, render with `scripts/diagrams/render.sh`, and look at the result. Templates are rendered only with `scripts/render.sh`. The example is Hermes and lives under `examples/hermes/`; `scripts/` and `manifests/` never name it.
