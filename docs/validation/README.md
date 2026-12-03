# Validation captures

Raw output of the manual's steps as they were run, one file per chapter, used as
the source for the "Expected output" blocks in the chapters. Secrets are
redacted at capture time (`<redacted>`, `<token>`, `<admin-pw>`, `<operator-pw>`).

| Directory | Cluster | Tenant | Date |
| --- | --- | --- | --- |
| `ttb76/` | OpenShift 4.22.22, RHOAI 3.5.0, RHCL 1.4.3, MCP Gateway 0.7.1, RHBK 26.4.18, ZTWIM 1.1.3, OpenShell 0.0.116 | `agentsec` (namespace `agentsec-agentops`, realm `agentsec`) | 2026-12-02 |

Chapters whose objects are cluster singletons (operators, platform, Keycloak
instance, SPIRE instance) were not applied on ttb76; those files compare the
manifests with the live objects the workshop had already created. The from-zero
run is pending a fresh cluster (see `docs/backlog.md`).
