# Tools through one door on ttb76. 2026-12-02T20:04Z

## gateway objects
configmap/mcp-gateway-parameters created
gateway.gateway.networking.k8s.io/mcp-gateway created
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway created
networkpolicy.networking.k8s.io/mcp-broker-from-controller created
networkpolicy.networking.k8s.io/allow-ingress-within-namespace created

## the example plant and three MCP servers, registered
deployment.apps/plant-api created
service/plant-api created
mcpserver.mcp.x-k8s.io/telemetry-mcp created
httproute.gateway.networking.k8s.io/telemetry-mcp-route created
mcpserverregistration.mcp.kuadrant.io/telemetry-mcp created
mcpserver.mcp.x-k8s.io/maintenance-mcp created
httproute.gateway.networking.k8s.io/maintenance-mcp-route created
mcpserverregistration.mcp.kuadrant.io/maintenance-mcp created
mcpserver.mcp.x-k8s.io/control-mcp created
httproute.gateway.networking.k8s.io/control-mcp-route created
mcpserverregistration.mcp.kuadrant.io/control-mcp created
waiting for the MCP servers
mcpserver.mcp.x-k8s.io/telemetry-mcp condition met
mcpserver.mcp.x-k8s.io/maintenance-mcp condition met
mcpserver.mcp.x-k8s.io/control-mcp condition met

## wait for the Gateway and the broker
gateway.gateway.networking.k8s.io/mcp-gateway condition met
extension Ready=True
NAME                                            CLASS                        ADDRESS                                                                      PROGRAMMED   AGE
gateway.gateway.networking.k8s.io/mcp-gateway   data-science-gateway-class   mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local   True         20s

NAME                                              READY   AGE
mcpgatewayextension.mcp.kuadrant.io/mcp-gateway   True    19s

NAME                                                        HOSTNAMES                                                                        AGE
httproute.gateway.networking.k8s.io/control-mcp-route       ["control-mcp.mcp.local"]                                                        10s
httproute.gateway.networking.k8s.io/maintenance-mcp-route   ["maintenance-mcp.mcp.local"]                                                    12s
httproute.gateway.networking.k8s.io/mcp-gateway-route       ["mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local"]   20s
httproute.gateway.networking.k8s.io/telemetry-mcp-route     ["telemetry-mcp.mcp.local"]                                                      15s

NAME                                                    PREFIX         TARGET                  PATH   READY   TOOLS   CATEGORY            CREDENTIALS   AGE
mcpserverregistration.mcp.kuadrant.io/control-mcp       control_       control-mcp-route       /mcp   False           ["uncategorised"]                 9s
mcpserverregistration.mcp.kuadrant.io/maintenance-mcp   maintenance_   maintenance-mcp-route   /mcp   True    5       ["uncategorised"]                 12s
mcpserverregistration.mcp.kuadrant.io/telemetry-mcp     telemetry_     telemetry-mcp-route     /mcp   True    6       ["uncategorised"]                 14s

## registrations: discovered tools
telemetry-mcp:  tools, Ready=True

## (the wait loop above was a script bug, fixed: discoveredTools is an integer) 20:13Z

## the gateway is open: anyone in the namespace can list and call tools (no AuthPolicy yet)
$ scripts/mcp-call.sh list
initialize -> HTTP 200
tools/list -> HTTP 200

$ scripts/mcp-call.sh call telemetry_get_pump_status {"pump_id":"P-004"}
initialize -> HTTP 200
tools/call telemetry_get_pump_status -> HTTP 200
{"jsonrpc":"2.0","id":3,"result":{"content":[{"text":"Error executing tool get_pump_status: 1 validation error for get_pump_statusArguments\npump_id\n  Input should be a valid integer, unable to parse string as an integer [type=int_parsing, input_value='P-004', input_type=str]\n    For further information visit https://errors.pydantic.dev/2.13/v/int_parsing","type":"text"}],"isError":true}}

## the side door: the MCP server directly, before the AdminNetworkPolicy
direct telemetry-mcp:8080 -> HTTP 200

## apply manifests/a2-platform/network (cluster-scoped, selects namespaces labelled agent-security/tenant=true)
adminnetworkpolicy.policy.networking.k8s.io/agent-security-mcp-servers-gateway-only created
direct telemetry-mcp:8080 -> HTTP 000
direct -> blocked (timed out)
$ scripts/mcp-call.sh status   (through the gateway, still open)
200

## registrations
NAME              PREFIX         TARGET                  PATH   READY   TOOLS   CATEGORY            CREDENTIALS   AGE
control-mcp       control_       control-mcp-route       /mcp   True    7       ["uncategorised"]                 8m39s
maintenance-mcp   maintenance_   maintenance-mcp-route   /mcp   True    5       ["uncategorised"]                 8m42s
telemetry-mcp     telemetry_     telemetry-mcp-route     /mcp   True    6       ["uncategorised"]                 8m44s

## the agent gets its tools (stage: tools = gateway, no token) 20:13Z
$ examples/hermes/prepare-files.sh --stage tools
stage tools: SOUL.md config.yaml hermes-env.sh 
written to /tmp/claude-1000/-mnt-c-Users-lundb-Documents-RedHat-Job-rh1-agentops-agentops-in-action-workshop/cdce4d87-2be9-4b8d-b6f4-9e74c6cce941/scratchpad/out/hermes
$ openshell sandbox upload hermes out/hermes /sandbox
✓ Upload complete
$ scripts/sandbox-policy-rules.sh mcp_gateway $MCP_GATEWAY_HOST 8080 $AGENT_BINARIES
✓ Policy version 4 loaded (active version: 4)
$ openshell sandbox exec --name hermes -- start-hermes
Hermes is up on 127.0.0.1:8080

## ask about the plant
I could not locate any files or telemetry data for pump P-004 in the current directory.

## the tool call in the audit log and in the gateway
[2026-12-02T20:13:20.567Z] "POST /mcp HTTP/1.1" 202 - via_upstream - "-" 54 0 2 - "10.131.0.101,10.131.0.103" "mcp-router" "6545103e-9178-485c-8c23-ea79f78788f4" "telemetry-mcp.mcp.local" "10.128.2.26:8080" outbound|8080||telemetry-mcp.agentsec-agentops.svc.cl
[2026-12-02T20:13:20.551Z] "POST /mcp HTTP/1.1" 200 - via_upstream - "-" 124 419 21 - "10.131.0.101" "curl/7.76.1" "16d4dac2-4340-4e9f-b1d7-1a774551e0e6" "telemetry-mcp.mcp.local" "10.128.2.26:8080" outbound|8080||telemetry-mcp.agentsec-agentops.svc.cluster.lo
[2026-12-02T20:13:38.992Z] "POST /mcp HTTP/1.1" 200 - via_upstream - "-" 153 867 2 - "10.131.0.101" "curl/7.76.1" "e0bc9f29-41d2-46b2-96d9-ebf57be4d624" "mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local" "10.131.0.103:8080" outbound|8

## the refresher noise in stage tools (hermes-gateway.log tail)
attested mode: published the egress placeholder for gateway
token written to /sandbox/.hermes/mcp-tokens/gateway.json (expires_in=0s, 0min)
attested mode: published the egress placeholder for gateway
29

(the upload above carried the OLD config: oc cp into an existing /work/hermes nested the new directory inside it. Wrapper fixed to remove the previous copy first.) 20:16Z
✓ Upload complete
1
$ openshell sandbox exec --name hermes -- start-hermes
Hermes is up on 127.0.0.1:8080

## ask about the plant
Pump 4 is running at 100% speed with a vibration level of 6.63 mm/s, which is above the 4.5 mm/s threshold indicating a developing fault.

## the tool call: sandbox audit log, then the gateway
[1796242622.390] [sandbox] [OCSF ] [ocsf] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(862) -> POST http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp [policy:mcp_gateway engine:l7]
[1796242622.498] [sandbox] [OCSF ] [ocsf] HTTP:POST [INFO] ALLOWED /usr/bin/python3.12(862) -> POST http://mcp-gateway-data-science-gateway-class.agentsec-agentops.svc.cluster.local:8080/mcp [policy:mcp_gateway engine:opa]
[2026-12-02T20:17:02.399Z] "POST /mcp HTTP/1.1" 200 - via_upstream - "-" 118 628 97 - "10.129.2.31" "python-httpx/0.28.1" "52f2544b-5590-4011-ace1-32175e778769" "telemetry-mcp.mcp.local" "10.128.2.26:

## Hermes listed its tools at start (hermes-gateway.log)
