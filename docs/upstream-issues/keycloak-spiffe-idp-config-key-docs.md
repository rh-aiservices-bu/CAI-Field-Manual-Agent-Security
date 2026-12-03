# Keycloak: SPIFFE identity provider reads the trust domain from `issuer`, not `trustDomain`

**Project:** keycloak/keycloak (RHBK 26.4.18, feature `spiffe`)
**Status:** not yet filed (documentation / admin API)

## Summary
Creating a `spiffe` identity provider through the admin REST API with a `trustDomain` config key fails 400 `Invalid trust domain name`. `SpiffeIdentityProviderConfig.getTrustDomain()` reads `IdentityProviderModel.ISSUER`, so the trust domain must be passed as `config.issuer` = `spiffe://<domain>` (matching `^spiffe://[a-z0-9.\-_]*$`). The admin console labels the field "Trust domain", which is how people arrive at the wrong key.

## Expected
Documentation of the config keys for the SPIFFE provider, or acceptance of `trustDomain` as an alias.

## Workaround
`{"alias":"spiffe","providerId":"spiffe","config":{"issuer":"spiffe://agentops.lab","bundleEndpoint":"https://.../keys"}}`.
