# Connect a UI on ttb76. 2026-12-02T20:17Z

## the agent relay, pointed at the exposed service
$ scripts/relay-set-host.sh default--hermes--openai.openshell.localhost
Waiting for deployment "agent-relay" rollout to finish: 0 of 1 updated replicas are available...
deployment "agent-relay" successfully rolled out
agent-relay.agentsec-agentops.svc:8787 -> default--hermes--openai.openshell.localhost via agentsec-openshell.agentsec-agentops.svc.cluster.local

## the console
serviceaccount/water-plant-ui created
deployment.apps/water-plant-ui created
service/water-plant-ui created
route.route.openshift.io/water-plant-ui created
Waiting for deployment "water-plant-ui" rollout to finish: 0 of 1 updated replicas are available...
deployment "water-plant-ui" successfully rolled out

## through the relay, plain HTTP, no certificate on the caller
{"id": "chatcmpl-f20ffa47fcae423c83bfe7f303574", "object": "chat.completion", "created": 1796242661, "model": "hermes-agent", "choices": [{"index": 0, "message": {"role": "assistant", "content": "pong"}, "finish_reason": "stop"}], "usage": {"prompt_tokens": 10053, "completion_tokens": 2, "total_tokens": 10055}}

## console route: https://water-plant-ui-agentsec-agentops.apps.ocp.ttb76.sandbox3447.opentlc.com
console -> HTTP 200
