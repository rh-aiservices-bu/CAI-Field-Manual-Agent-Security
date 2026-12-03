# SPIRE on ttb76. 2026-12-02T20:23Z

Not installed here: ttb76 already runs ZTWIM 1.1.3 with the five cluster CRs (workshop GitOps). Comparison, then the SVID test pod.

## manifest vs live
| CR | field | manifest | live |
| --- | --- | --- | --- |
| ZeroTrustWorkloadIdentityManager | trustDomain | agentops.lab | agentops.lab |
| SpireServer | jwtIssuer | https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com | https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com |
| SpireServer | defaultJWTValidity / X509 / CA | 5m0s / 1h0m0s / 24h0m0s | 5m0s / 1h0m0s / 24h0m0s |
| SpireAgent | nodeAttestor.k8sPSATEnabled | true | true |
| SpiffeCSIDriver | pluginName | csi.spiffe.io | csi.spiffe.io |
| SpireOIDCDiscoveryProvider | jwtIssuer / managedRoute | https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com / true | https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com / true |

## what runs
NAME READY PHASE
spire-agent-g5chl true Running
spire-agent-jbhdf true Running
spire-agent-p2rn8 true Running
spire-agent-pmjhr true Running
spire-agent-vgg2p true Running
spire-agent-wmngj true Running
spire-server-0 true,true Running
spire-spiffe-csi-driver-58w9w true,true Running
spire-spiffe-csi-driver-c9w49 true,true Running
spire-spiffe-csi-driver-f56qg true,true Running
spire-spiffe-csi-driver-jsk9f true,true Running
spire-spiffe-csi-driver-mwwbs true,true Running
spire-spiffe-csi-driver-zntht true,true Running
spire-spiffe-oidc-discovery-provider-54b7bfdbf8-mggpc true Running
zero-trust-workload-identity-manager-controller-manager-59mdkwm true Running

## the discovery document
{
    "issuer": "https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com",
    "jwks_uri": "https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com/keys",
    "authorization_endpoint": "",
    "response_types_supported": [
        "id_token"
    ],
    "subject_types_supported": [
        "public"
    ],
    "id_token_signing_alg_values_supported": [
        "RS256",
keys: 3 key(s), kid ['tAKSaGeDi9Jt', 'HPs2QLmAtIWE', 'NQu5anYhpnO7']

## the test pod fetches its own SVIDs
$ scripts/render.sh manifests/c1-spire/test/svid-test-pod.yaml.tmpl | oc apply -f -
pod/svid-test created
pod phase: Pending
Error from server (BadRequest): container "fetch" in pod "svid-test" is waiting to start: CreateContainerError

## the JWT-SVID, decoded
Traceback (most recent call last):
  File "<stdin>", line 5, in <module>
ValueError: not enough values to unpack (expected 2, got 1)

## the test pod, second attempt (the image has no shell: run the binary directly) 20:28Z
pod/svid-test created
pod phase: Failed
{"terminated":{"containerID":"cri-o://3b8eac8ec196615a174946152f4447f7dd33af4b0d3fb7f6ebfa40adebf1daeb","exitCode":1,"finishedAt":"2026-12-02T20:28:48Z","reason":"Error","startedAt":"2026-12-02T20:28:47Z"}} {"terminated":{"containerID":"cri-o://7b999deda1ef1352453ed000dfd139a4e50fce183eaa99237515046c591fffa3","exitCode":1,"finishedAt":"2026-12-02T20:28:48Z","reason":"Error","startedAt":"2026-12-02T20:28:47Z"}}
$ oc logs svid-test -c x509
rpc error: code = PermissionDenied desc = no identity issued

$ oc logs svid-test -c jwt
rpc error: code = PermissionDenied desc = no identity issued

## the JWT-SVID, decoded (scripts/decode-jwt.sh)
Traceback (most recent call last):
  File "<stdin>", line 5, in <module>
ValueError: not enough values to unpack (expected 2, got 1)

## the test pod, third attempt (wait 20 s for the registration entry) 20:31Z
pod/svid-test created
pod phase: Succeeded

$ oc logs svid-test -c x509
Received 1 svid after 1.006303112s

SPIFFE ID:		spiffe://agentops.lab/ns/agentsec-agentops/sa/default
Hint:			default
SVID Valid After:	2026-12-02 20:31:41 +0000 UTC

$ oc logs svid-test -c jwt
token(spiffe://agentops.lab/ns/agentsec-agentops/sa/default):
	eyJhbGciOiJSUzI1NiIsImt...

## the JWT-SVID, decoded (scripts/decode-jwt.sh)
header: {"alg": "RS256", "kid": "NQu5anYhpnO766Wyaur4dsa5ZftFVCsm", "typ": "JWT"}
{
  "aud": [
    "agent-security-test"
  ],
  "exp": "1796243831 (2026-12-02T20:37:11Z)",
  "iat": "1796243531 (2026-12-02T20:32:11Z)",
  "iss": "https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com",
  "sub": "spiffe://agentops.lab/ns/agentsec-agentops/sa/default"
}
