# The example images

Source for the two images the example uses, kept here so you can read what is
inside them and rebuild with your own changes. This repository does not build
them; build and push yourself, then set `AGENT_IMAGE` / `OPENSHELL_CLI_IMAGE` in
`examples/hermes/env.sh`.

| File | Image | What |
| --- | --- | --- |
| `Containerfile` | `waterplant-hermes` | Hermes installed system-wide (so `/usr/local/bin/hermes` is readable under OpenShell's default filesystem policy), a forked `mcp` client that surfaces a gateway 403 as a 403 (python-sdk#2110), the `hermes_otel` tracing plugin, and the two helpers below |
| `start-hermes.sh` | in the image as `/usr/local/bin/start-hermes` | (re)starts Hermes from the uploaded `/sandbox/hermes` files; runs the token refresher first |
| `mcp-token-refresh.py` | in the image | keeps Hermes' MCP token file fresh: password grant, or publishes the OpenShell placeholder when `MCP_TOKEN_PLACEHOLDER` is set |
| `Containerfile.cli` | `openshell-cli` | the OpenShell CLI pinned to the gateway's version plus an ssh client (`sandbox create` and `sandbox upload` need one) |

```sh
podman build --platform linux/amd64 -t waterplant-hermes:dev -f examples/hermes/image/Containerfile examples/hermes/image/
podman build --platform linux/amd64 -t openshell-cli:0.0.116 -f examples/hermes/image/Containerfile.cli examples/hermes/image/
```

Things to know before rebuilding, all stated in the files' own comments:

- The base image and the Hermes fork are pinned loosely (a floating base tag, a
  shallow clone). Two builds minutes apart differed once; one lost the
  `skip_auth` patch the relay path depends on. Check after a build:
  `podman run --rm <image> sh -c 'grep -rl skip_auth /usr'`.
- Keep the CLI version equal to the gateway chart version (0.0.116). The pair
  speaks a versioned protocol and a mismatch shows up as an odd failure, not a
  version complaint.
- TODO(owner): the Containerfile pulls a personal-org base image and clones a
  personal fork; decide what to upstream before publishing.
