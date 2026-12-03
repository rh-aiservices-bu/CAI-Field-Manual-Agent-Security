# Attested identity on ttb76. 2026-12-02T20:29Z

## the realm delta (scripts/apply-realm-identity.sh)
realm agentsec on https://sso.apps.ocp.ttb76.sandbox3447.opentlc.com
  idp spiffe: created (spiffe://agentops.lab, https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com/keys)
  flow clients-federated: copied from clients
  execution federated-jwt: ALTERNATIVE
  realm clientAuthenticationFlow: clients-federated
  client delegation-broker: created <- spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell
  mapper aud-delegation-broker: created
  mapper preferred-username: already present
  client spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox: created
  mapper aud-mcp-gateway-resource: created
  mapper preferred-username: created
  mapper aud-agent: created
  per-tool scopes: 18 created, 0 already present (all attached to the agent client as default)
done. The agent client's id is the azp the gateway will see: spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox

## the realm now
  File "<string>", line 1
    import sys,json; [print(f"  {c[\"clientId\"]:70s} auth={c.get(\"clientAuthenticatorType\",\"-\"):14s} fullScope={c.get(\"fullScopeAllowed\")} sub={c.get(\"attributes\",{}).get(\"jwt.credential.sub\",\"\")}") for c in sorted(json.load(sys.stdin), key=lambda c: c["clientId"]) if not c["clientId"].startswith(("account","admin-cli","broker","realm-management","security-admin"))]
                                    ^
SyntaxError: unexpected character after line continuation character
  idp spiffe spiffe {'syncMode': 'LEGACY', 'bundleEndpoint': 'https://spire-oidc.apps.ocp.ttb76.sandbox3447.opentlc.com/keys', 'issuer': 'spiffe://agentops.lab', 'showInAccountConsole': 'NEVER'}
  clientAuthenticationFlow: clients-federated

## the two credential Secrets for the keeper Deployments
secret/operator-credentials created
secret/realm-admin-credentials created

## the gateway gets a badge: helm upgrade with values-openshell-spiffe.yaml 20:30Z
Release "agentsec-openshell" has been upgraded. Happy Helming!
STATUS: deployed
REVISION: 2
partitioned roll out complete: 1 new pods have been updated...

## the gateway pod now mounts the Workload API
spiffe-workload-api csi.spiffe.io
agentsec-openshell
expected SPIFFE ID of the gateway: spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell
expected SPIFFE ID of a sandbox:  spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox

## gateway log: SPIFFE

## the realm clients now (redo of the listing above)
| clientId | authenticator | fullScopeAllowed | jwt.credential.sub | default scopes |
| --- | --- | --- | --- | --- |
| agentsec-agentops/control-mcp | client-secret | True |  |  |
| agentsec-agentops/maintenance-mcp | client-secret | True |  |  |
| agentsec-agentops/telemetry-mcp | client-secret | True |  |  |
| delegation-broker | federated-jwt | True | spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell | roles, groups |
| mcp-gateway | client-secret | True |  | roles, groups |
| spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox | federated-jwt | False | spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox | 20 (roles, groups + 18 tool-* scopes) |

## the token-exchange profile and the provider holding the operator token (scripts/seed-mcp-provider.sh) 20:32Z
Provider profile lint passed.
Imported 1 provider profile.
profile mcp-token-exchange imported
✓ Created provider mcp
provider mcp created
NAME   TYPE                CREDENTIAL_KEYS   CONFIG_KEYS
model  model-endpoint      1                 0
mcp    mcp-token-exchange  1                 0

$ openshell provider get mcp
Provider:
  Id: 97919790-5e99-4edd-86a7-b585f2d5461a
  Name: mcp
  Type: mcp-token-exchange
  Resource version: 1
  Credential keys: operator_token
  Config keys: <none>

## the re-stamp keeper (manifests/c2-identity/operator-token-restamp.yaml.tmpl)
configmap/operator-token-restamp created
deployment.apps/operator-token-restamp created
networkpolicy.networking.k8s.io/openshell-gateway-ingress-from-restamp created
Waiting for deployment "operator-token-restamp" rollout to finish: 0 of 1 updated replicas are available...
deployment "operator-token-restamp" successfully rolled out
[20:33:13] could not mint an operator token; retrying in 60s

## re-stamp keeper after the no-python fix
Found 2 pods, using pod/operator-token-restamp-5846b5b5bd-q55v5
[20:33:13] could not mint an operator token; retrying in 60s
[20:34:13] could not mint an operator token; retrying in 60s
[20:34:25] re-stamped mcp (cached exchanged tokens dropped); next in 900s

## recreate the sandbox with BOTH providers (the binding is built at create time) 20:35Z
✓ Deleted sandbox hermes
$ openshell sandbox create --name hermes --from $AGENT_IMAGE --cpu 2 --memory 4Gi --no-tty --detach --provider model --provider mcp
[13.4s] Image pulled
[13.4s] Image pulled

## the sandbox pod now mounts the Workload API too
spiffe-workload-api csi.spiffe.io

## two placeholders, no credential (seen from inside)
OPENAI_API_KEY=openshell:resolve:env:v1...

## the three doors again, then the attested files
✓ Policy version 2 loaded (active version: 2)
✓ Policy version 3 loaded (active version: 3)
✓ Policy version 4 loaded (active version: 4)
$ examples/hermes/prepare-files.sh --stage attested --tracing
stage attested + tracing: SOUL.md config.yaml hermes-env.sh hermes-otel-config.yaml 
export MCP_PASSWORD=''
export MCP_TOKEN_URL=''
export MCP_TOKEN_PLACEHOLDER='${MCP_GATEWAY_TOKEN}'
✓ Upload complete
Hermes is up on 127.0.0.1:8080

## the token file holds the placeholder, not a token
{
  "access_token": "${MCP_GATEWAY_TOKEN}",
  "token_type": "bearer",
  "expires_in": 0,
  "expires_at": 1796243803.0626538

## ask
> Use your tools: what is the status of pump 4?
Pump 4 is running at 100% speed with elevated vibration at 6.57 mm/s, above the 4.5 mm/s threshold for a developing fault.

## the exchange, as the OpenShell gateway logged it
2026-12-02T20:35:48.754642Z  INFO request{method=POST path="/openshell.v1.OpenShell/CreateSandbox" request_id="5755333d-611d-4bc9-add6-6414
2026-12-02T20:36:02.275878Z  INFO request{method=POST path="/openshell.v1.OpenShell/IssueSandboxToken" request_id="3ad017fc-8a51-424a-854a-
2026-12-02T20:36:44.524667Z  INFO request{method=POST path="/openshell.v1.OpenShell/ExchangeProviderSubjectToken" request_id="debf9bcc-08b6

## the agent re-exposed for the relay
  URL: https://default--hermes--openai.openshell.localhost:8080/

## where the MCP placeholder lives
$ openshell sandbox exec -- env | grep -E "OPENAI_API_KEY|MCP_GATEWAY_TOKEN"
OPENAI_API_KEY=openshell:resolve:env:v18428030930700489439_OPENAI_API_
$ ... /proc/<hermes pid>/environ
sh: line 1: /proc/164/environ: Permission denied

## what the gateway received: the Authorino decision for the tools/call carries the identity
{"level":"info","ts":"2026-12-02T20:37:00Z","logger":"authorino.service.auth","msg":"outgoing authorization response","request id":"3e6327c0-fb23-4e19-a7d0-482a99a74620","authorized":true,"response":"
