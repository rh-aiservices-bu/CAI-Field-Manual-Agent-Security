# Scripts

All scripts expect `source scripts/env.sh` first (and `source examples/<name>/env.sh`
where an agent-specific value is needed). None writes a secret to disk.

| Script | Chapter | Does |
| --- | --- | --- |
| `install.sh --section sandbox\|user\|identity\|provenance [--from <chapter>] [--dry-run]` | Automated Setup | runs one section's chapters in order with the chapters' own scripts and waits; skips cluster singletons that already exist |
| `verify.sh [--section ...]` | Automated Setup, every chapter's Verification | read-only: one ok/FAIL line per check, exit 1 on any FAIL |
| `env.sh` | Before you start | derives every name from `TENANT` and the cluster domain |
| `preflight.sh` | Before you start | checks tools, login, catalog, storage, model inputs |
| `approve-installplans.sh <pins.txt>` | Operators, Keycloak, SPIRE | approves InstallPlans whose CSVs are all pinned |
| `kuadrant-restart-if-stuck.sh` | Platform | clears Kuadrant's start-up dependency race |
| `openshell-client-bundle.sh` | The OpenShell gateway | registers the gateway with a workstation CLI |
| `openshell-via-pod.sh` (source it) | The OpenShell gateway | makes every `openshell` command run inside the CLI pod (Pod variant) |
| `seed-model-provider.sh` | The OpenShell gateway | imports the model profile and stores the model key in the gateway |
| `sandbox-policy-rules.sh <rule> <host> <port> [binary...]` | Sandbox the agent | opens one network door |
| `mcp-register.sh <name> <prefix> <hint>` | Tools through one door | route + registration for one MCP server |
| `mcp-call.sh [-t TOKEN] list\|call\|status` | Tools, Gate, Intersection | a one-file MCP client that shows HTTP codes |
| `gateway-rollout.sh` | Gate, Intersection, Provenance | restarts Envoy and probes until policy is live |
| `mlflow-sandbox-token.sh`, `mlflow-experiment-id.sh` | The agent's own traces | token and experiment for the agent's exporter |
| `relay-set-host.sh <host>` | Connect a UI | points the agent relay at the exposed sandbox service |
| `keycloak-enable-features.sh` | Keycloak | turns on `spiffe` and `client-auth-federated` on an existing Keycloak |
| `realm-apply.sh <tools.tsv>` | The realm | renders and applies the realm import |
| `kc-tool-role.sh list\|grant\|revoke` | The realm, Gate, Intersection | a user's tool roles from the command line (what the admin console does) |
| `kc-token.sh`, `decode-jwt.sh` | The realm, and everywhere a token is read | password grant; print a JWT |
| `apply-realm-identity.sh` | Attested identity | the realm delta through the admin API |
| `seed-mcp-provider.sh` | Attested identity | token-exchange profile + provider in the gateway |
| `provenance-apply.sh` | The verified actor in MLflow | collector, policy, EnvoyFilter in order |
| `serve.sh` | (authoring) | Hugo dev server |
| `diagrams/render.sh` | (authoring) | regenerates every SVG in `assets/images/` |
