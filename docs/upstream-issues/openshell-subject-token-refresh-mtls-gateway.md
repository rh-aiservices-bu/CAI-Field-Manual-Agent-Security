# OpenShell: a broker-only subject credential cannot be refreshed when the gateway authenticates with mTLS

**Project:** NVIDIA/OpenShell 0.0.116 (provider token grants, #1987 / PR #1970)
**Status:** not yet filed

## Summary
A `token_grant` profile's `subject_token.source: provider_credential` makes the stored credential broker-only, which by design "cannot declare workload injection metadata such as env vars, static placement, refresh, or token grant metadata". The stored user token therefore expires with the IdP's access token lifetime (1800 s here) and the gateway has no way to renew it. `--from-oidc-token` would renew natively, but requires the gateway to be registered for OIDC login; a gateway whose CLI access is mTLS has no such path.

## Expected
A refresh hook for broker-only credentials (refresh token, or re-run a configured grant), or documentation that the subject credential must be re-stamped externally.

## Workaround
A Deployment that mints a fresh user token and runs `openshell provider update <provider> --credential operator_token=...` every 900 s. Side effect used on purpose: the update bumps the provider revision and drops the cached exchanged tokens.
