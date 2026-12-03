# Sandbox the agent on ttb76. 2026-12-02T20:07Z

## create the sandbox (model provider attached, nothing started)
$ openshell sandbox create --name hermes --from quay.io/rlundber/waterplant-hermes:test3 --cpu 2 --memory 4Gi --no-tty --detach --provider model

  [0.0s] Requesting compute...
[3.1s] Sandbox allocated
[10.6s] Image pulled
[10.6s] Image pulled
[10.6s] Image pulled
[11.7s] Image pulled
[11.7s] Image pulled

## what Kubernetes sees
NAME              AGE
default--hermes   13s
NAME                                                      SA                                       PHASE     LABELS
agentsec-openshell-0                                      agentsec-openshell                       Running   map[app.kubernetes.io/instance:agentsec-openshell app.kubernetes.io/managed-by:Helm app.kubernetes.io/name:openshell app.kubernetes.io/version:0.0.116 apps.kubernetes.io/pod-index:0 controller-revision-hash:agentsec-openshell-6b8c6cfc9 helm.sh/chart:helm-chart-0.0.116 statefulset.kubernetes.io/pod-name:agentsec-openshell-0 topology.kubernetes.io/region:us-east-2 topology.kubernetes.io/zone:us-east-2a]
default--hermes                                           agentsec-openshell-sandbox               Running   map[agents.x-k8s.io/sandbox-name-hash:e505cf42 topology.kubernetes.io/region:us-east-2 topology.kubernetes.io/zone:us-east-2b]

## the placeholder, not the key (pod env)
OPENAI_API_KEY=... (0 chars)

## what runs in the box before the agent is started
    PID USER     COMMAND
      1 root     /opt/openshell/bin/openshell-sandbox --workdir /sandbox
     32 sandbox  /bin/bash -l
     60 root     ps -eo pid,user,args

## the default policy
Version:      1
Hash:         dcf2c584dc4abcba610592f02f9ca9692ab9492ff1e7255febdba8a8b4d8633e
Status:       Effective
Source:       sandbox
Config rev:   2879760445070717564
...
(lines: 5)

## prepare and upload the agent files (stage: sandbox = model only)
$ examples/hermes/prepare-files.sh --stage sandbox
stage sandbox: SOUL.md config.yaml hermes-env.sh 
written to /tmp/claude-1000/-mnt-c-Users-lundb-Documents-RedHat-Job-rh1-agentops-agentops-in-action-workshop/cdce4d87-2be9-4b8d-b6f4-9e74c6cce941/scratchpad/hermes-files
3:# api_key is an environment reference that Hermes expands inside the sandbox,
28:  api_key: ${OPENAI_API_KEY}
$ openshell sandbox upload hermes out/hermes /sandbox
Uploading /work/hermes-files -> sandbox:/sandbox
✓ Upload complete
$ openshell sandbox exec --name hermes -- ls /sandbox/hermes-files
hermes-files
lost+found
SOUL.md
config.yaml
hermes-env.sh

(upload redone with the directory named hermes: start-hermes reads /sandbox/hermes)
✓ Upload complete
SOUL.md
config.yaml
hermes-env.sh

## the default policy (openshell policy get --full -o json), summarised
top-level keys: ['active_version', 'config_revision', 'hash', 'policy', 'policy_source', 'sandbox', 'scope', 'status', 'version']
filesystem_policy: present {"include_workdir": true, "read_only": ["/usr", "/lib", "/proc", "/dev/urandom", "/app", "/etc", "/var/log"], "read_write": ["/tmp", "/dev/null"]}...
landlock: present {"compatibility": "best_effort"}...
process: absent 
network_policies: absent 
network_middlewares: absent 

## start the agent
$ openshell sandbox exec --name hermes -- start-hermes
Hermes is up on 127.0.0.1:8080

## what the agent could not do: the model is denied
{"id": "chatcmpl-d8bdce685cdf40e0976a9b4ca8dd2", "object": "chat.completion", "created": 1796242187, "model": "hermes-agent", "choices": [{"index": 0, "message": {"role": "assistant", "content": "API call failed after 3 retries: Connection error."}, "finish_reason": "error"}], "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0}, "hermes": {"completed": false, "partial": false, "failed": true, "error": "Connection error.", "error_code": "agent_error"}}

$ openshell logs hermes --since 5m --source sandbox | grep DENIED | tail -3
[1796242203.436] [sandbox] [OCSF ] [ocsf] NET:OPEN [MED] DENIED /usr/bin/python3.12(313) -> maas-rhdp.apps.maas.redhatworkshops.io:443 [policy:- engine:opa] [reason:network connections not allowed by policy]
[1796242206.062] [sandbox] [OCSF ] [ocsf] NET:OPEN [MED] DENIED /usr/bin/python3.12(313) -> maas-rhdp.apps.maas.redhatworkshops.io:443 [policy:- engine:opa] [reason:network connections not allowed by policy]
[1796242210.890] [sandbox] [OCSF ] [ocsf] NET:OPEN [MED] DENIED /usr/bin/python3.12(313) -> maas-rhdp.apps.maas.redhatworkshops.io:443 [policy:- engine:opa] [reason:network connections not allowed by policy]

## open the model door (one dynamic network rule, applied live)
$ scripts/sandbox-policy-rules.sh model_endpoint $MODEL_HOST 443 $AGENT_BINARIES
+ openshell policy update hermes --rule-name model_endpoint --add-endpoint maas-rhdp.apps.maas.redhatworkshops.io:443:full:rest:enforce --binary /usr/bin/python3 --binary /usr/bin/python3.12 --binary /usr/local/bin/hermes --wait
✓ Policy version 2 submitted (hash: e46aac453e96)
✓ Policy version 2 loaded (active version: 2)

## the agent answers
API call failed after 3 retries: Connection error.

## the rule as the policy now holds it
{
 "model_endpoint": {
  "binaries": [
   {
    "path": "\\\\wsl.localhost\\Ubuntu\\usr\\bin\\python3.12"
   },
   {
    "path": "/usr/local/bin/hermes"
   }
  ],
  "endpoints": [
   {
    "access": "full",
    "enforcement": "enforce",
    "host": "maas-rhdp.apps.maas.redhatworkshops.io",
    "port": 443,
    "protocol": "rest"
   }
  ],
  "name": "model_endpoint"
 }
}

## expose the agent's API through the gateway
$ openshell service expose hermes 8080 openai
✓ Exposed service openai on sandbox hermes -> 127.0.0.1:8080
  URL: https://default--hermes--openai.openshell.localhost:8080/

## sandbox pod labels after start
{"agents.x-k8s.io/sandbox-name-hash":"e505cf42","topology.kubernetes.io/region":"us-east-2","topology.kubernetes.io/zone":"us-east-2b"}

(the rule above was recorded with mangled binary paths by the WSL oc wrapper; the Pod wrapper now passes one quoted command. Rule re-applied, same name replaces it)
✓ Policy version 3 submitted (hash: dffa49d4be8d)
✓ Policy version 3 loaded (active version: 3)
binaries: ['\\\\wsl.localhost\\Ubuntu\\usr\\bin\\python3.12', '/usr/local/bin/hermes', '/usr/bin/python3', '/usr/bin/python3.12']
endpoint: {'access': 'full', 'enforcement': 'enforce', 'host': 'maas-rhdp.apps.maas.redhatworkshops.io', 'port': 443, 'protocol': 'rest'}

## the agent answers
Hello! How can I help?

## the audit log shows the allowed call
[1796242329.096] [sandbox] [OCSF ] [ocsf] NET:OPEN [INFO] ALLOWED /usr/bin/python3.12(313) -> maas-rhdp.apps.maas.redhatworkshops.io:443 [policy:model_endpoint engine:opa]
[1796242329.151] [sandbox] [OCSF ] [ocsf] HTTP:POST [INFO] ALLOWED POST http://maas-rhdp.apps.maas.redhatworkshops.io:443/v1/chat/completions [policy:model_endpoint engine:l7]
