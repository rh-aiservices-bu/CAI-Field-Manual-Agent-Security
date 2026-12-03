# Sandbox the agent

Nothing here is applied with `oc`: a sandbox is created through the OpenShell
gateway (`openshell sandbox create`), and its policy is edited with `openshell
policy ...`. This directory holds the reference copy of a policy as the chapter
leaves it, for `openshell policy get <sandbox>` to be diffed against.

| File | What |
| --- | --- |
| `policy-default.json` | `openshell policy get <sandbox> --rev 1 --full -o json`: what a sandbox gets before any rule (filesystem_policy, landlock; no network at all) |
| `policy-after-chapter.json` | the same at the end of this chapter: plus the `model_endpoint` network rule |
| `policy-end-of-section.json` | at the end of the section: `model_endpoint`, `mcp_gateway`, `mlflow_tracing` |

Scripts used by the chapter: `scripts/sandbox-policy-rules.sh` (adds one named
network rule), `examples/hermes/prepare-files.sh` (writes the files the example
agent is started from). The example's values live in `examples/hermes/env.sh`.
