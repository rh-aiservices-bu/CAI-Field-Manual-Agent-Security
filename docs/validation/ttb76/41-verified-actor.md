# The verified actor in MLflow, ttb76. 2026-12-02T20:44Z

$ scripts/provenance-apply.sh
rolebinding.rbac.authorization.k8s.io/mcp-provenance-collector-mlflow created
deployment.apps/mcp-provenance-collector created
service/mcp-provenance-collector created
authpolicy.kuadrant.io/mcp-authz-policy configured
envoyfilter.networking.istio.io/mcp-provenance-accesslog created
Waiting for deployment "mcp-provenance-collector" rollout to finish: 0 of 1 updated replicas are available...
deployment "mcp-provenance-collector" successfully rolled out
now run scripts/gateway-rollout.sh so the changed policy loads into a fresh Envoy

$ scripts/gateway-rollout.sh
[20:45:12] restarting the gateway Envoy (attempt 1)
[20:45:45] gateway answers an unauthenticated initialize with 401; restart the agent so it reconnects
Hermes is up on 127.0.0.1:8080

## collector pod
NAME                                        READY       PHASE
mcp-provenance-collector-7f46c7cd4f-77ks7   true,true   Running
2026-12-02T20:44:52.589003+00:00 stitcher: starting: experiment=3 gateway_service=mcp-gateway-agentsec port=4319 tick=1.0s unmatched_timeout=300.0s

## one turn
Pump 2 is running at 85% speed with a bearing temperature of 45.6°C and vibration of 1.97 mm/s, within safe limits.

## the gateway wrote it down: the AGENT-ACTOR access-log line (mcps hop)
AGENT-ACTOR ts=2026-12-02T20:46:06.113Z reqid=1d896006-1115-9400-9257-bf64391355bd authority=telemetry-mcp.mcp.local path=/mcp
  tool=get_pump_status
  server=agentsec-agentops/telemetry-mcp
  mcpmethod=tools/call
  actor={"chain":[{"role":"subject","sub":"operator"},{"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],"jti":"ntrtte:1dbf7587-8ac3-a9c1-3d88-847a1401d563"}
  status=200 dur=60

## the stitcher filed it under the agent trace
2026-12-02T20:44:52.589003+00:00 stitcher: starting: experiment=3 gateway_service=mcp-gateway-agentsec port=4319 tick=1.0s unmatched_timeout=300.0s
2026-12-02T20:46:06.800415+00:00 stitcher: attached 1, orphaned 0, pending 0
trace tr-18518b23066612ac97e167144914febb service: hermes-agent | provenance.actor tag: {"chain":[{"role":"subject","sub":"operator"},{"role":"agent","sub":"spiffe://agentops.lab/ns/agentsec-agentops/sa/agentsec-openshell-sandbox"}],"jti":"ntrtte:1
  span: tool.mcp_gateway_telemetry_get_pump_status | parent: llm.qwen3-235b-a22b | {}
  span: gateway verified: get_pump_status | parent: tool.mcp_gateway_telemetry_get_pump_status | {'mcp_method': '"tools/call"', 'server': '"agentsec-agentops/telemetry-mcp"', 'tool': '"get_pump_status"'}
traces: 1
