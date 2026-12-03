# Per-tool token minting: the OpenShell patch

State as of 2026-12-02: built, published, half verified, **paused**. The manual's
chapter is `content/agent-security/experimental/per-tool-tokens.md`; this directory
holds what a person resuming the work needs to know. No binaries, no patch file:
the source of record is the fork's working tree.

| | |
| --- | --- |
| Fork | `https://github.com/RHRolun/openshell` (upstream `ai-openshell/openshell`; `NVIDIA/OpenShell` redirects there) |
| Branch | `per-tool-scopes`, based on tag `v0.0.116` (`d1155aa70`) |
| Images | `quay.io/rlundber/openshell-{gateway,supervisor,cli}:per-tool-2` (public; all report `--version 0.0.0`) |
| Diff | **uncommitted working-tree changes** in the owner's local clone. First thing to do when resuming: commit them to the branch. |

## The change, file by file

| File | What |
| --- | --- |
| `proto/openshell.proto` | `mcp_method` (6), `mcp_name` (7) on `ProviderCredentialTokenGrantAudienceOverride` |
| `crates/openshell-providers/src/profiles.rs` | serde fields on the override profile; proto round-trip both ways; validator compares selectors (two overrides collide only when their selectors are identical); 3 tests |
| `crates/openshell-server/src/grpc/provider.rs` | emits an MCP-qualified credential key when an override declares a selector |
| `crates/openshell-supervisor-network/src/l7/token_grant_injection.rs` | `McpCallSelector`; key parser; matcher takes the selector; specificity ordering (tool 20M > method 10M > none 0); 5 tests |
| `crates/openshell-supervisor-network/src/proxy.rs` | captures the selector where the body is already parsed (hoisted to function scope) |
| `crates/openshell-supervisor-network/src/l7/relay.rs` | the two non-MCP relay call sites pass `None` |

Key encoding: `host \t port \t path \t mcp=tools/call/<tool> \t provider:credential`. A key without `mcp=` carries no constraint.

Deliberate decisions: a tool-qualified key never matches non-MCP traffic; JSON-RPC batches fall back to the unqualified key; the selector is a parameter, not a field on the evaluation context (70 construction sites).

## Found in-cluster, not by unit tests

1. **The validator rejected every per-tool profile** (three overrides on one endpoint linted as a three-way ambiguity). Fixed on the branch; proven differentially (stock CLI: 3 errors, patched: passes).
2. **A third image is needed: the CLI.** Lint and import validate client-side, so a stock CLI never lets the profile reach a patched gateway.
3. **`protocol: rest` disables the feature silently.** Bodies are parsed only for `jsonrpc`/`mcp` protocols. The manual's profile says `rest`. `mcp` rejects `access:` presets; use `rules` or `mcp.allow_all_known_mcp_methods: true`.

## Open hazards

- No `deny_unknown_fields` in the profile parser: a stock CLI accepts and ignores the selectors. Add before upstreaming.
- Version skew: an older supervisor's fixed-count key split folds `mcp=` into the ignored tail and would apply a tool-scoped credential to any request on the endpoint. Gateway and supervisor must move together; sandboxes must be recreated.

## Building

The shipped `deploy/docker/Dockerfile.*` only COPY prebuilt binaries. Three self-contained Containerfiles on the branch compile from source:

```sh
podman build --platform linux/amd64 -f Containerfile.supervisor-selfbuild -t <reg>/openshell-supervisor:<tag> .
podman build --platform linux/amd64 -f Containerfile.gateway-selfbuild    -t <reg>/openshell-gateway:<tag> .
podman build --platform linux/amd64 -f Containerfile.cli-selfbuild        -t <reg>/openshell-cli:<tag> .
```

libc per image: supervisor musl static (alpine); gateway glibc on trixie (Z3 needs GCC 13+); CLI musl static on `ubi9/ubi-minimal` plus `openssh-clients`.

## Deploying

Helm values on the chart: `image.{repository,tag}` for the gateway, `supervisor.image.{repository,tag}` for the supervisor, both explicit. `supervisor_image` applies to newly created sandboxes only; recreate, do not restart.

## Where it stands

Proven: validator fix; gateway round trip (import, storage, export with selectors); supervisor image delivery to a new sandbox; 134/134 + 19/19 tests.
Not proven: the supervisor selecting the tool-qualified key at egress (a `tools/call` returned 403, not 502, so no injection was attempted).

## Next steps when resumed

1. Commit the diff.
2. Add `deny_unknown_fields`; rebuild all three images.
3. Find why the probe endpoint was not credential-bound (`protocol: mcp` vs `rest` is the likely variable).
4. Realm: per-tool scopes as optional scopes; a real operator token in the probe provider; observe requested `aud`/`scope` at the token endpoint.
5. Decide `protocol: mcp` for the manual's own profile.

## The alternative

One HTTPRoute and Service alias per *group* of tools (so the URL differs) gives per-group scoping with no OpenShell change, at roughly 90 objects per tenant instead of about 19.
