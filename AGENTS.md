# Repository Guidance

Hugo Extended >= 0.168 + Dart Sass + Go >= 1.27 documentation site (theme via Hugo
modules, no Node.js - but `sass` must be on PATH for the SCSS pipeline). README.md is
the source of truth for setup and architecture.

This repo is the **CAI Field Manual for Agent Security** - it owns the manual
(`content/agent-security/`), the manifests and scripts the manual applies
(`manifests/`, `scripts/`), and imports
[`CAI-Field-Manual-Shell`](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Shell)
as a Hugo module for look-and-feel and rules. Layouts, assets, static and scripts live
in the Shell repo - propose chrome changes there, not here.

Two layout files are local overrides: `layouts/_partials/td-variant-selector.html`
(this site has no `params.customize`; Shell's `renderStatus()` tail would dangle - see
its provenance header) and `layouts/_shortcodes/visualizer.html` (inline styles for the
flow embed). `assets/images/` and `static/visualizers/` are content-owned and stay local.

## Before you push: the publication gate (mandatory)

There is no test suite. The only correctness check is the production build:

```sh
hugo --cleanDestinationDir --gc --minify --environment production \
  --printPathWarnings 2>&1 | grep -i warn | grep -v "css.Sass: libsass"
```

No output = clean. Build failure or any other WARN = not done. The root 404 is expected:
with a path in baseURL the dev server serves at
`http://localhost:1313/CAI-Field-Manual-Agent-Security/`.

## Content rules

- One manual, in `content/agent-security/`. Sections: `sandbox/` (stands alone), then
  `user-permissions/`, `agent-identity/`, `provenance/`. Titles carry **no** iterators
  ("Operators", not "A.1: Operators"); the sidebar numbers them.
  Appendices, `reference/`, `demos/`, `experimental/` after. Weights are sparse; keep them so.
- **Every chapter follows the page skeleton, in this order:** front matter; the repo-root
  `[!TIP]` and the not-official-docs `[!IMPORTANT]`; `## What this is, in plain words`
  (analogy-first, assumes the reader has never met the technology, says why we add it and
  what it does, before any command); a diagram wherever there is a flow; `## Version Notes`
  with a **Validation status** row; `## Prerequisites` with `{{< relref >}}` links;
  `## Installation` with `### Step N:`; `## Verification` with the command and its literal
  "Expected output:"; inline known issues; `## Next step`.
- **Status-gate verification.** Every command is followed by a verify command and the
  output actually observed. Outputs were captured on a real cluster; where a step could not
  be run, the Validation status row says so and the output is marked as expected, not seen.
- **Inline known issues**, where the reader hits them: `## Issue N: <title> {#issue-N}`,
  then `**Issue:**` (a tracker link, or "not yet filed; reproduced live and documented in
  this guide" with the draft under `docs/upstream-issues/`), `**Status:**`, then
  `### Symptoms`, `### Diagnosis` (read-only commands), `### Workaround` (or `### Status`
  when there is none), and a `[!NOTE]` stating what the workaround costs. Other pages link
  to issues by anchor. `docs/upstream-issues/INDEX.md` lists every unfiled reference.
- Display options: one variant axis, `cli` (`pod` | `workstation` | `all`), declared in
  `hugo.yaml`. Never delete a variant block to fix a rendering complaint - markdown and
  llms.txt outputs show all variants.
- **No customize tokens.** Cluster-specific values come from `scripts/env.sh` and appear in
  prose as `<angle-bracket>` placeholders. `grep -rn customize content` must stay empty.
- Diagrams are generated: `scripts/diagrams/*.py` write `.excalidraw`, rendered to
  `assets/images/*.svg`. Edit the generator, not the SVG. Reference images as
  `![alt](images/<name>.svg)`.
  Diagram rules: show how information *flows* (left to right or top to bottom, arrows
  labelled with what travels); one idea per diagram - split rather than crowd; no text may
  overlap another element (render and look at it: `scripts/diagrams/render.sh`, then open the
  SVG); one colour per plane from `exdraw.C`; no section/chapter iterators in labels.
- Internal links are always `{{< relref "..." >}}`. Fenced code always carries a language
  (`sh`, `yaml`, `text`, `toml`).
- Nothing under `manifests/` or `scripts/` contains a secret. Keys and passwords are read
  from the environment at run time. `*.yaml.tmpl` files are rendered with `scripts/render.sh` after
  `source scripts/env.sh`.
- Section and chapter intros state what the section adds and why; they do not end on
  what is still missing.
- Scripts and manifests are generic: nothing under `scripts/` or `manifests/` names the
  worked example. Example-specific values live in `examples/<name>/env.sh`.
- Acronyms and terms are explained once, in Before You Start's glossary
  (`before-you-start#glossary`, grouped tables: term, stands for, plain words, why it is
  here). A chapter links there on first heavy use instead of redefining; a new technology
  gets its glossary rows in the same change.
- Denials are proven from the component that decided (Authorino's `authorized:false`, the
  gateway's 403 line), never from the agent's sentence: a refused tool call can make the
  model invent an answer. Questions put to the example agent vary in text (a request
  number), because Hermes derives a session from an identical first message and may answer
  from history without calling a tool.
- Honesty markers are load-bearing: "untested", "experimental", "not executed on the shared
  test cluster" stay until the thing is actually run.
- LF line endings everywhere (`.gitattributes` enforces it).

## Git

The repository owner commits and pushes. Agents and tools working in this tree stage and
show diffs; they do not run `git commit`, `git commit --amend`, `git rebase` or `git push`.

## Do not touch without re-diffing

Chrome files live in the Shell repo. If you propose shell changes there, those files are
pinned oink v1.4.0 copies with one deliberate change each; see the Shell's `AGENTS.md`.

## Updating the shell

Edit the Shell import's `version:` hash in `hugo.yaml` to the new commit
(`git ls-remote https://github.com/rh-aiservices-bu/CAI-Field-Manual-Shell main | cut -c1-12`).
Hugo resolves the pinned commit directly; to keep `go.mod`/`go.sum` in sync run
`go get github.com/rh-aiservices-bu/CAI-Field-Manual-Shell@<hash>` (not `hugo mod get`, not
`hugo mod tidy`). Verify `hugo mod graph` still shows `github.com/pgsty/oink v1.4.0`, and
re-check whether the `td-variant-selector.html` override is still needed
(`grep -n "reading as" ../CAI-Field-Manual-Shell/layouts/_partials/td-variant-selector.html`).
Re-run the publication gate.

## Artifacts (manifests, scripts, examples)

- `manifests/<sec><n>-<chapter>/` per chapter; `*.yaml` applied as-is, `*.yaml.tmpl` rendered with `scripts/render.sh` from `scripts/env.sh`. Every directory has a README naming its files. No secret in the tree: passwords come from the environment at apply time or from `oc create secret` in the chapter.
- Multi-line generated YAML goes through `*_BLOCK` variables filled by a script (`scripts/realm-apply.sh`), never through templating logic in YAML.
- Operators: pinned `startingCSV`, `installPlanApproval: Manual`, a `pins.txt` per directory for `scripts/approve-installplans.sh`.
- `scripts/` are generic and read only variables; everything the worked example owns lives in `examples/hermes/` (`env.sh`, `tools.tsv`, `files/`, `manifests/`, `prepare-files.sh --stage sandbox|tools|user-token|attested [--tracing]`, `register-tools.sh`).
- Provider profiles in `profiles/` (`model-endpoint`, `mcp-token-exchange`); provider names from `MODEL_PROVIDER` / `MCP_PROVIDER`.
- Render templates only with `scripts/render.sh` (explicit variable list; bare `envsubst` clobbers `$HOME` and friends inside inline pod scripts). Validate with `scripts/render.sh f | oc apply --dry-run=client -f -` against a cluster that has the CRDs; kustomize directories with `oc kustomize <dir>`.
