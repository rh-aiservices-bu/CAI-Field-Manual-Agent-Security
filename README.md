Rendered site: https://rh-aiservices-bu.github.io/CAI-Field-Manual-Agent-Security/

# CAI Field Manual for Agent Security

A field manual for running an AI agent on OpenShift so that it cannot reach what it
should not, cannot hold a secret, and every tool call is checked against *who asked* and
*which agent is asking*:

- **Sandbox the agent.** NVIDIA OpenShell: the gateway, a sandboxed agent that
  receives placeholders instead of credentials, tools through one MCP Gateway, and the
  agent's own traces in MLflow. Stands alone.
- **Give the agent an identity.** Keycloak roles gate every tool call;
  SPIFFE/SPIRE gives the sandbox an attested identity and Keycloak mints a token naming
  both human and agent, enforced at the gateway; the verified decision lands in the
  agent's own trace.

Every command is followed by a verify step with the output actually observed, and known
issues are documented where the reader hits them, with workarounds and tracker references.

This repo is the **rendered site + all content + the manifests and scripts the manual
applies**. Look-and-feel and build rules come from the
[`CAI-Field-Manual-Shell`](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Shell) Hugo
module. Built with [Hugo](https://gohugo.io/) and the [OINK](https://oink.pgsty.com/) theme.

## Where things live

- `content/agent-security/` - the manual: Overview `_index.md`, `sandbox/`,
  `user-permissions/`, `agent-identity/`, `provenance/`, appendices,
  `reference/`, `demos/`, `experimental/`
- `manifests/` - what the chapters apply, one directory per chapter (`a1-operators` ...
  `d1-provenance`); `*.yaml.tmpl` files are rendered with `scripts/render.sh` after
  `source scripts/env.sh`
- `scripts/` - `env.sh` (every derived name, the one place to change them), per-chapter
  helpers, `install.sh` (all sections, gated), `verify.sh`, `diagrams/` (generators)
- `charts/vendor/` - the OpenShell Helm chart 0.0.116 as tested, with its OCI digest
- `gitops/` - Argo CD Applications over `manifests/` (appendix)
- `examples/hermes/` - everything specific to the worked example (values, the files uploaded
  into the sandbox, the plant and MCP server manifests, the image sources)
- `profiles/` - the two OpenShell provider profiles (model endpoint, MCP token exchange)
- `experimental/` - the per-tool token patch artifacts
- `docs/upstream-issues/` - ready-to-paste issue bodies for limitations not yet filed upstream
- `data/home.yaml` - landing page; `docs/` - backlog, validation captures
  (`docs/validation/ttb76/`, the raw output every Expected output block comes from), upstream
  issue drafts
- `assets/images/` (generated diagrams) and `static/visualizers/` (interactive explainer)

## Disclaimers

- **Orientation, not a support statement.** Commands and versions reflect what worked during
  field work on a test cluster when the manual was written.
- **Not official product documentation.** Field notes from prototypes, maintained by project
  contributors.
- **Validation status.** Tenant-level chapters were executed end to end on a test cluster
  (December 2026). Operator, Keycloak-instance and SPIRE-instance chapters were compared with a
  live cluster but not yet run from zero; every chapter's Version Notes table says which.

## Versions this manual was validated with

| Component | Version |
| --- | --- |
| OpenShift | 4.22 (4.19+ required) |
| NVIDIA OpenShell (gateway, supervisor, CLI) | 0.0.116 |
| Red Hat OpenShift AI | 3.5 |
| Red Hat Connectivity Link / MCP Gateway operator | 1.4.3 / 0.7.1 |
| Red Hat build of Keycloak | 26.4.18 |
| Zero Trust Workload Identity Manager | 1.1.3 |
| Agent Sandbox operator | 0.9.0 |

## Clone and render locally

Prerequisites: Hugo Extended >= 0.168 (`hugo version`), Go >= 1.27, Dart Sass on PATH
(`sass --version`; `npm install -g sass-embedded` if missing).

```sh
git clone https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security.git
cd CAI-Field-Manual-Agent-Security
hugo server
```

With a path in `baseURL` the dev server serves at
`http://localhost:1313/CAI-Field-Manual-Agent-Security/` - a 404 at the root is expected.

### Publication gate

```sh
hugo --cleanDestinationDir --gc --minify --environment production \
  --printPathWarnings 2>&1 | grep -i warn | grep -v "css.Sass: libsass"
```

No output = clean. The only WARN allowed is the known oink LibSass deprecation.

## One-time admin

- **GitHub Pages**: Settings -> Pages -> Source = **GitHub Actions**.

## License

Apache-2.0 (see `LICENSE`).
