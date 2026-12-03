# OpenShell: token_grant scopes are fixed per profile, so an MCP token cannot be narrowed to the tool in flight

**Project:** NVIDIA/OpenShell 0.0.116
**Status:** not yet filed (limitation; a patch exists in the manual's experimental chapter)

## Summary
`token_grant.scopes` is a fixed list per profile and `audience_overrides` select by host/port/path. MCP is a single `/mcp` path with the tool named in the JSON-RPC body, so there is no way to request a different scope (or audience) per tool call. With Keycloak optional client scopes per tool, every minted token carried zero roles; attaching them as default scopes works but yields a token with every delegable role instead of one.

## Expected
A way to derive scopes (or audience) from the request body for `protocol: mcp` endpoints, e.g. a `scope_template` using the MCP tool name.

## Workaround
Default scopes on the agent client (intersection still holds, per-call narrowing lost).
