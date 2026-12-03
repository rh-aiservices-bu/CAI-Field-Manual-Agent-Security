# Keycloak: FederatedJWTClientAuthenticator reports every failure as client_not_found / invalid_client

**Project:** keycloak/keycloak (RHBK 26.4.18)
**Status:** not yet filed

## Summary
`FederatedJWTClientAuthenticator` never calls `context.setClient()`, so a wrong `jwt.credential.sub`, an untrusted issuer, an unreachable bundle endpoint, a missing execution in the flow and `Multiple clients matches attributes` all surface to the caller as the same `invalid_client` / `client_not_found`. The real reason is only in the server log.

## Expected
Distinct error descriptions, or at least a server-side `WARN` that names which check failed (some do; not all).

## Workaround
Check in order: client exists with `clientAuthenticatorType: federated-jwt`; `jwt.credential.sub` equals the SVID `sub` exactly; no second client with the same `sub`; flow contains `federated-jwt`; bundle endpoint reachable from Keycloak.
