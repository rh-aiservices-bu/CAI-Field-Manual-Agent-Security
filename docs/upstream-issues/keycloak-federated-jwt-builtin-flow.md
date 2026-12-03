# Keycloak: `federated-jwt` is only added to the built-in client flow of realms created with the feature on

**Project:** keycloak/keycloak (RHBK 26.4.18, feature `client-auth-federated`, see #42634)
**Status:** not yet filed

## Summary
`DefaultAuthenticationFlows.clientAuthFlow()` adds the `federated-jwt` execution to a realm's built-in `clients` flow only when `CLIENT_AUTH_FEDERATED` is enabled at realm creation. A realm imported before the feature was turned on keeps the four stock executions, and the admin API refuses to add one to a built-in flow (`It is illegal to add execution to a built in flow`). Every client set to `federated-jwt` in such a realm then fails as `client_not_found`.

## Expected
Enabling the feature should add the execution to existing realms' built-in flows, or the admin API should allow it, or the realm should warn.

## Workaround
Copy the built-in flow (`POST /authentication/flows/clients/copy`), add `federated-jwt` as ALTERNATIVE, bind the copy as the realm's `clientAuthenticationFlow`.
