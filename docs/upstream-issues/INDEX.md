# Upstream issue drafts

Ready-to-paste issue bodies for limitations this manual reproduced and documented. None has been filed yet; when one is, replace the "not yet filed" line in the chapter's issue block with the tracker link and move the row here to "Filed".

## Not yet filed

| Draft | Title | Component | Referenced from |
| --- | --- | --- | --- |
| [`hermes-otel-dns-precheck-warning`](hermes-otel-dns-precheck-warning.md) | hermes_otel: start-up reachability pre-check resolves DNS itself and warns falsely inside a sandbox |  | sandbox/trace-the-agent |
| [`keycloak-federated-jwt-builtin-flow`](keycloak-federated-jwt-builtin-flow.md) | Keycloak: `federated-jwt` is only added to the built-in client flow of realms created with the feature on |  | troubleshooting, agent-identity/attested-identity |
| [`keycloak-federated-jwt-error-reporting`](keycloak-federated-jwt-error-reporting.md) | Keycloak: FederatedJWTClientAuthenticator reports every failure as client_not_found / invalid_client |  | agent-identity/attested-identity |
| [`keycloak-spiffe-idp-config-key-docs`](keycloak-spiffe-idp-config-key-docs.md) | Keycloak: SPIFFE identity provider reads the trust domain from `issuer`, not `trustDomain` |  | troubleshooting, agent-identity/attested-identity |
| [`kuadrant-operator-dependency-resolution-once`](kuadrant-operator-dependency-resolution-once.md) | Kuadrant operator: dependency presence is checked only at start-up |  | troubleshooting, sandbox/platform |
| [`kuadrant-wasm-envoy-startup-probe`](kuadrant-wasm-envoy-startup-probe.md) | Kuadrant on OpenShift Gateway API: Envoy's default startup probe is too short with the policy module loaded |  | sandbox/tools-through-the-gateway |
| [`kuadrant-wasm-inplace-reload`](kuadrant-wasm-inplace-reload.md) | Kuadrant: policy module does not load reliably into a running Envoy (RHCL 1.4.3, OpenShift Gateway API) |  | troubleshooting, user-permissions/gate-tools-on-user |
| [`kuadrant-wasm-shim-okhttpresponse-unsupported-fields`](kuadrant-wasm-shim-okhttpresponse-unsupported-fields.md) | Kuadrant wasm-shim: unsupported OkHttpResponse fields fail the request instead of being ignored |  | troubleshooting, provenance/verified-actor |
| [`mcp-gateway-broker-trace-propagation`](mcp-gateway-broker-trace-propagation.md) | MCP Gateway broker: no trace-context propagation, and x-mcp-toolname stamped on protocol requests |  | troubleshooting, provenance/verified-actor |
| [`mcp-gateway-extension-targetref-namespace-default`](mcp-gateway-extension-targetref-namespace-default.md) | MCP Gateway operator: `MCPGatewayExtension.spec.targetRef.namespace` default is not applied |  | troubleshooting, sandbox/tools-through-the-gateway |
| [`mcp-gateway-olm-dependency-namespace`](mcp-gateway-olm-dependency-namespace.md) | MCP Gateway operator: the RHCL dependency is resolved into the dependent's namespace |  | troubleshooting, sandbox/operators |
| [`mcp-lifecycle-operator-open-networkpolicy`](mcp-lifecycle-operator-open-networkpolicy.md) | MCP lifecycle operator: the generated NetworkPolicy allows ingress from every source |  | troubleshooting, sandbox/platform |
| [`openshell-agent-sandbox-preflight-client-render`](openshell-agent-sandbox-preflight-client-render.md) | OpenShell Helm chart: the Agent Sandbox preflight fails every client-side render |  | sandbox/openshell-gateway |
| [`openshell-egress-proxy-custom-ca`](openshell-egress-proxy-custom-ca.md) | OpenShell: the sandbox egress proxy trusts public roots only; no way to add a CA |  | troubleshooting, sandbox/trace-the-agent |
| [`openshell-legacy-provider-no-credential`](openshell-legacy-provider-no-credential.md) | OpenShell: a provider of the legacy `openai` type injects no credential into the sandbox |  | troubleshooting, sandbox/openshell-gateway |
| [`openshell-policy-update-merges-rule`](openshell-policy-update-merges-rule.md) | OpenShell: `policy update --add-endpoint` with an existing `--rule-name` merges into the rule |  | sandbox/sandbox-the-agent |
| [`openshell-subject-token-refresh-mtls-gateway`](openshell-subject-token-refresh-mtls-gateway.md) | OpenShell: a broker-only subject credential cannot be refreshed when the gateway authenticates with mTLS |  | troubleshooting, agent-identity/attested-identity |
| [`openshell-token-grant-cache-revocation-lag`](openshell-token-grant-cache-revocation-lag.md) | OpenShell: cached exchanged tokens keep a revoked role working until the cache or subject credential changes |  | agent-identity/enforce-intersection |
| [`openshell-token-grant-per-tool-scope`](openshell-token-grant-per-tool-scope.md) | OpenShell: token_grant scopes are fixed per profile, so an MCP token cannot be narrowed to the tool in flight |  | agent-identity/attested-identity |
| [`openshift-gateway-controller-loadbalancer-default`](openshift-gateway-controller-loadbalancer-default.md) | OpenShift Gateway API: a Gateway's Service defaults to LoadBalancer |  | troubleshooting, sandbox/tools-through-the-gateway |
| [`ztwim-jwtissuer-mismatch-silent`](ztwim-jwtissuer-mismatch-silent.md) | ZTWIM: a jwtIssuer mismatch between SpireServer and SpireOIDCDiscoveryProvider is not reported |  | agent-identity/spire |
| [`ztwim-managed-route-host-length`](ztwim-managed-route-host-length.md) | ZTWIM: SpireOIDCDiscoveryProvider managedRoute fails when the default host exceeds 63 characters |  | troubleshooting, agent-identity/spire |

## Filed upstream (cited directly, no draft)

| Issue | What |
| --- | --- |
| [modelcontextprotocol/python-sdk#2110](https://github.com/modelcontextprotocol/python-sdk/issues/2110) | the streamable-HTTP client raises on a non-2xx POST, so a gateway 403 surfaces as a timeout |
| [kuadrant/mcp-gateway#575](https://github.com/kuadrant/mcp-gateway/issues/575) | the broker forwards no trace context |
| [keycloak/keycloak#42634](https://github.com/keycloak/keycloak/issues/42634), [#43394](https://github.com/keycloak/keycloak/issues/43394) | federated-jwt client authentication and its `iss` handling |
| [NVIDIA/OpenShell#1987](https://github.com/NVIDIA/OpenShell/issues/1987), [PR #1970](https://github.com/NVIDIA/OpenShell/pull/1970) | SPIFFE-backed provider token grants |
