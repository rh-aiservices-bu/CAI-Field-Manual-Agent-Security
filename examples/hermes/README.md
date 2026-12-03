# Example: Hermes and the water plant

Everything specific to the worked example lives here; `scripts/` and `manifests/`
never mention it.

| Path | What |
| --- | --- |
| `env.sh` | the example's values (sandbox name, images, binaries, MCP servers) - source after `scripts/env.sh` |
| `tools.tsv` | one `server<TAB>tool` per line; drives `scripts/realm-apply.sh` |
| `files/` | what gets uploaded into the sandbox: Hermes config, env, soul, tracing config (templates) |
| `prepare-files.sh` | renders `files/` for a stage: `sandbox`, `tools`, `user-token`, `attested`, each `--tracing` |
| `manifests/` | plant-api, one MCPServer template, the console |
| `register-tools.sh` | deploys the plant and the three servers and registers them with the gateway |

The agent image (`waterplant-hermes`) carries `start-hermes`, a token refresher
and the `hermes_otel` plugin; `skip_auth` (loopback callers need no bearer) is a
patch in that image. To bring your own agent, see the manual's reference page.
