# ZTWIM: SpireOIDCDiscoveryProvider managedRoute fails when the default host exceeds 63 characters

**Project:** openshift/zero-trust-workload-identity-manager (Red Hat Zero Trust Workload Identity Manager 1.1.3)
**Status:** not yet filed

## Summary
With `managedRoute: true`, the operator uses the host of `spec.jwtIssuer` verbatim as the Route host. The naming the documentation leads to, `spire-spiffe-oidc-discovery-provider-zero-trust-workload-identity-manager.<apps domain>`, has a 73-character first label. DNS labels cap at 63, so the Route is rejected while the Deployment and Service come up fine.

## Observed
`oc get spireoidcdiscoveryprovider cluster -o yaml` shows `RouteAvailable: False`, reason `ManagedRouteCreationFailed`, message containing `spec.host: Invalid value`. Health looks green everywhere else.

## Expected
Either a short default label, a validation error on the CR that names the limit, or a `spec.route.host` field independent of the issuer.

## Workaround
Set `jwtIssuer` (on both SpireServer and SpireOIDCDiscoveryProvider) to a short host, e.g. `https://spire-oidc.<apps domain>`.
