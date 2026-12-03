# Backlog

Things this manual knows it owes. Dated, so a reader can tell how long each has been open.

| Since | Item | Why it is not done |
| --- | --- | --- |
| 2026-12-02 | Swap `quay.io/rlundber/waterplant-hermes:test3` and `quay.io/rlundber/openshell-cli:test1` for `quay.io/rh-aiservices-bu/...` tags | Images are published from a personal org; the attested-mode refresher only exists in `test3` |
| 2026-12-02 | From-zero run of A.1, A.2, B.1, C.1 on a fresh cluster | Validation so far is on a shared cluster where the cluster-scoped operators and singletons pre-existed |
| 2026-12-02 | Validate the `workstation` CLI variant (port-forward + ssh-backed `sandbox create`/`upload`) | Only the `pod` variant has been run |
| 2026-12-02 | Re-validate on OpenShell 0.1.x | The 0.1.x page is documentation reading only |
| 2026-12-02 | Prove the supervisor half of per-tool token minting | See `experimental/per-tool-tokens` |
| 2026-12-02 | File the upstream issues drafted in `docs/upstream-issues/` and replace "not yet filed" | Owner files from their accounts |

## Added during Phase B (artifacts), 2026-12-02

- `scripts/install.sh` (Quick Start) is not written yet; it is built last, after Phase C proves the per-chapter steps.
- `scripts/verify.sh` is not written yet; same reason.
- `manifests/a4-sandbox/policy-after-chapter.yaml` is to be captured from `openshell policy get` on ttb76 in Phase C.
- The SVID test pod uses the upstream `ghcr.io/spiffe/spire-agent:1.12.4` image for its `spire-agent api fetch` client; confirm it pulls and the socket path matches on ttb76, or switch to the Red Hat image by digest.
- Workstation variant of `openshell-client-bundle.sh` (port-forward) is untested for `sandbox create`/`upload`.
- The example's `register-tools.sh` waits on `MCPServer` Ready; confirm the condition name the 3.5 lifecycle operator reports.
- Hermes stages `sandbox`/`tools` set `MCP_TOKEN_PLACEHOLDER=no-gate-yet` so the image's refresher stays quiet before Keycloak exists; verify `start-hermes` behaves and the gateway (no AuthPolicy) accepts the call (Phase C gate).
- Stale note dropped: on 0.0.116 the sandbox pod DOES carry `openshell.ai/managed-by: openshell` (checked on ttb76), so the chart's own NetworkPolicy selector is not mismatched; the `openshell-chart-networkpolicy-label-mismatch` issue draft is withdrawn.
- Phase C finding: right after `sandbox create` on 0.0.116 the sandbox pod carries only `agents.x-k8s.io/sandbox-name-hash`; `openshell.ai/managed-by` was seen on the workshop tenant's long-running pod but not on a fresh one. Re-check at the end of the run; keep the manual's NetworkPolicies on the hash label either way, and keep the chart-label note as an observation, not an issue.
- Phase C finding: the model placeholder is NOT in the pod's environment (`oc exec` shows it empty); it is injected into processes started through `openshell sandbox exec` (`OPENAI_API_KEY=openshell:resolve:env:v<rev>_OPENAI_API_KEY`, 57 chars). The chapter must show it via `openshell sandbox exec`, not `oc exec`.
- Phase C finding (Hermes): without an `X-Hermes-Session-Id` header every request lands in one default session, so a follow-up question may be answered from history without a tool call (seen: after a revoke the agent "answered" the reservoir level without calling the gateway). Chapters must send a fresh session id per question when demonstrating denials; the console does this already.
- Phase C finding (hermes_otel): the plugin logs `mlflow unreachable at mlflow-relay... (name does not resolve)` at start - its pre-check resolves DNS itself, which the sandbox does not allow - yet spans arrive fine through the proxy. Known harmless noise; mention in the tracing chapter.
- Phase C finding (OpenShell): `policy update --add-endpoint` with an existing `--rule-name` MERGES binaries into the rule; it does not replace it. To change a rule: `--remove-rule <name>` then add again. sandbox-policy-rules.sh's comment corrected.
- Phase C finding (Pod wrapper): `oc cp` of a directory into an existing directory nests it; the wrapper removes the previous copy first. The sandbox side (`sandbox upload`) overwrites files in place.
- Phase C finding (SPIRE test pod): `ghcr.io/spiffe/spire-agent` is distroless; the test pod runs the binary directly (two containers, jwt and x509).
- Phase C finding (OpenShell token_grant): for a DYNAMIC credential the supervisor's proxy PLACES the Authorization header on requests to the profile's endpoint; MCP_GATEWAY_TOKEN is never in the sandbox environment and whatever the agent sends in that header is replaced (verified in the workshop: no header -> 200, literal `${MCP_GATEWAY_TOKEN}` -> 200). The attested stage's "placeholder in the token file" is therefore only a marker that keeps Hermes' client happy; the chapter must say the proxy adds the token, not that it substitutes a placeholder.
- Phase C finding (Hermes): when a tool call is refused the model sometimes invents a value instead of reporting the refusal (seen: "88.1%" after a revoke). Every denial in the manual is proven from Authorino's decision or the gateway's 403, never from the agent's sentence.
- Phase C finding (Hermes sessions, precise): `/v1/chat/completions` derives a session id from the conversation's first user message (`_derive_chat_session_id`), so the SAME question twice continues one session and the second answer can come from history with no tool call. `X-Hermes-Session-Id` opts into explicit continuity. Demonstrations must vary the question text (the manual appends a request number).
- Diagram `tool-call-flow.svg` (reference/architecture) is the dense 18-hop map migrated from the workshop; several hop labels still touch boxes. Rework into one diagram per band (question in, identity minted, gate decides, tool runs) before publishing.
