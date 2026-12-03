# The OpenShell gateway on ttb76, tenant agentsec. 2026-12-02T19:59Z

## namespace, SCC binding
namespace/agentsec-agentops created
rolebinding.rbac.authorization.k8s.io/agentsec-openshell-sandbox-privileged-scc created

## helm upgrade --install
Release "agentsec-openshell" does not exist. Installing it now.
NAME: agentsec-openshell
LAST DEPLOYED: Wed Dec  2 20:59:13 2026
NAMESPACE: agentsec-agentops
STATUS: deployed
REVISION: 1
TEST SUITE: None

## network policies, CLI pod
networkpolicy.networking.k8s.io/openshell-gateway-ingress created
networkpolicy.networking.k8s.io/openshell-sandbox-ingress created
deployment.apps/openshell-cli created
Waiting for deployment "openshell-cli" rollout to finish: 0 of 1 updated replicas are available...
deployment "openshell-cli" successfully rolled out

## what is running
pod/agentsec-openshell-0
pod/openshell-cli-5886b84d46-ns45p
secret/agentsec-openshell-credential-storage-key-encryption-key
secret/agentsec-openshell-jwt-keys
secret/openshell-client-tls
secret/openshell-server-tls
secret/sh.helm.release.v1.agentsec-openshell.v1
service/agentsec-openshell

## gateway answers the CLI
openshell -> CLI pod in agentsec-agentops
Error:   × No active gateway.
  │ Set one with: openshell gateway select <name>
  │ Or register one with: openshell gateway add <endpoint>

command terminated with exit code 1

## helm values that matter
USER-SUPPLIED VALUES:
agentSandbox:
  preflight:
    enabled: false
podSecurityContext:
  fsGroup: null
resources:
  limits:
    cpu: 500m
    memory: 512Mi
  requests:
    cpu: 50m
    memory: 128Mi
securityContext:
  runAsUser: null
server:
  auth:
    allowUnauthenticatedUsers: true
  providerTokenGrants:
    spiffe:
      enabled: false

## CLI pod fixed (render.sh instead of bare envsubst): gateway answers
No gateways found.

Register a gateway with: openshell gateway add <endpoint>
Error:   × No active gateway.
  │ Set one with: openshell gateway select <name>
  │ Or register one with: openshell gateway add <endpoint>

command terminated with exit code 1

## CLI pod (rendered with scripts/render.sh): gateway registered at start-up
  NAME       ENDPOINT                                                             TYPE   SOURCE  AUTH
* openshell  https://agentsec-openshell.agentsec-agentops.svc.cluster.local:8080  local  user    mtls
$ openshell sandbox list
No sandboxes found.

## seed the model provider (scripts/seed-model-provider.sh)
Provider profile diagnostics:
  error /work/tmp.Fz9vWVQ6Cs profile=- field=file unsupported provider profile file format
Error:   × provider profile lint failed

command terminated with exit code 1

$ openshell provider get model
Error:   × code: 'Some requested entity was not found', message: "provider not found"

command terminated with exit code 1

## seed the model provider (scripts/seed-model-provider.sh), second run after the .yaml-suffix fix
Provider profile lint passed.
Imported 1 provider profile.
profile model-endpoint imported (host maas-rhdp.apps.maas.redhatworkshops.io)
✓ Created provider model
provider model created
NAME   TYPE            CREDENTIAL_KEYS   CONFIG_KEYS
model  model-endpoint  1                 0

$ openshell provider get model
Provider:

  Id: 1e49700f-ba85-4aa4-8c2a-a8fbb0dd31e5
  Name: model
  Type: model-endpoint
  Resource version: 1
  Credential keys: OPENAI_API_KEY
  Config keys: <none>
