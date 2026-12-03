# Attested identity

| Path | What |
| --- | --- |
| `values-openshell-spiffe.yaml` | the one Helm value that mounts the SPIFFE Workload API into the gateway and sandboxes |
| `../../profiles/mcp-token-exchange-profile.yaml.tmpl` | the provider profile whose `token_grant` mints the MCP token by two-stage exchange |
| `operator-token-restamp.yaml.tmpl` | Deployment that renews the gateway's stored operator token (reads Secret `operator-credentials`) |

Scripts: `scripts/apply-realm-identity.sh` (the realm delta: SPIRE identity provider, flow,
broker and agent clients, per-tool scopes), `scripts/seed-mcp-provider.sh` (profile +
provider in the gateway). The sandbox must be recreated with `--provider $MCP_PROVIDER`
and files rendered with `prepare-files.sh --stage attested` for the example.
