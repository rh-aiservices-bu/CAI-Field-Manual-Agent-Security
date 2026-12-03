# ZTWIM: a jwtIssuer mismatch between SpireServer and SpireOIDCDiscoveryProvider is not reported

**Project:** openshift/zero-trust-workload-identity-manager 1.1.3
**Status:** not yet filed

## Summary
`SpireServer.spec.jwtIssuer` ends up in every JWT-SVID's `iss`; `SpireOIDCDiscoveryProvider.spec.jwtIssuer` is what the discovery document advertises. If they differ, third-party verifiers (Keycloak here) reject every token with messages that read like key problems, and both CRs report Ready.

## Expected
A condition on either CR when the two values differ, since the operator owns both.

## Workaround
Derive both from one variable; verify with `curl .../.well-known/openid-configuration | jq .issuer` against `oc get spireserver cluster -o jsonpath='{.spec.jwtIssuer}'`.
