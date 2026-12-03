# Demos

Two scripted walkthroughs over the manual's own scripts. Both expect
`source scripts/env.sh; source examples/hermes/env.sh; source scripts/openshell-via-pod.sh`
and the identity section complete. Each step was run by hand during validation;
the scripts as a whole have NOT been run yet (see the Demos page).

| Script | Shows |
| --- | --- |
| `revoke-and-deny.sh` | a role revoked in Keycloak is refused at the gateway on the next call, then granted back |
| `provenance-chain.sh` | one tool call, the gateway's actor line, and the nested span in MLflow |
