---
title: "Sandbox the Agent"
description: "Create the sandbox, see what makes it a sandbox, start the agent inside it and talk to it - then learn the two kinds of policy that decide what the box allows, using the rules the example needs."
weight: 14
---

Create the sandbox, see what makes it a sandbox, start the agent inside it and talk to it - then learn the two kinds of policy that decide what the box allows, using the rules the example needs.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A sandbox in OpenShell is an ordinary pod with an extraordinary first process. That first process is the **supervisor**: it starts before the agent, sets up the walls - which paths exist, which network destinations answer, which user the agent runs as - and only then starts the agent as a child it watches. The agent cannot see past the walls, cannot change them, and cannot read the real credentials: it is handed placeholders, and the supervisor swaps in the real values at the moment traffic leaves the box.

New sandboxes start with every network door shut, so the first thing you will see the agent do is fail. You will read the denial in the audit log, open one door - the model endpoint - and watch it answer. After that, two short parts explain the rules you just relied on: the **static** rules that are fixed when the sandbox is created, and the **dynamic** rules you can change while it runs.

![Inside the sandbox pod](images/sandbox-section.svg)

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| OpenShell | 0.0.116 (gateway and CLI) | `sandbox create`, `sandbox upload`, `sandbox exec`, `policy update`, `service expose`, `logs`. |
| Agent image | `quay.io/rlundber/waterplant-hermes:test3` | Hermes plus a start script; source in `examples/hermes/image/`. Any image works as a sandbox; this one is the example. |
| Model | any OpenAI-compatible endpoint | The test cluster used a hosted Qwen model. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | Every expected output below was seen. |

## Prerequisites

* [The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) completed: the CLI answers, provider `model` exists.
* In this shell: `source scripts/env.sh`, `source examples/hermes/env.sh`, and the CLI variant you chose there (`source scripts/openshell-via-pod.sh` for the Pod variant). `MODEL_BASE_URL` and `MODEL_NAME` exported.

## Installation

### Step 1: Create the sandbox with the model provider attached

```sh
openshell sandbox create --name "$SANDBOX_NAME" --from "$AGENT_IMAGE" \
  --cpu 2 --memory 4Gi --no-tty --detach --provider "$MODEL_PROVIDER"
```

Expected output:

```text
Created sandbox: hermes
  [0.0s] Requesting compute...
  [3.1s] Sandbox allocated
  [11.7s] Image pulled
```

`--provider model` attaches the credential from the previous chapter. The binding is made now, at creation: a provider cannot be attached to a running sandbox. Nothing has been started yet; the image is pulled and the supervisor is waiting.

### Step 2: See what makes it a sandbox

Kubernetes sees a `Sandbox` object and a pod named `default--<sandbox>`, running as the ServiceAccount the SCC binding named:

```sh
oc get sandbox -n "$NS"
oc get pods -n "$NS" -o custom-columns=NAME:.metadata.name,SA:.spec.serviceAccountName,PHASE:.status.phase
```

Expected output:

```text
NAME              AGE
default--hermes   13s
NAME                             SA                           PHASE
agentsec-openshell-0             agentsec-openshell           Running
default--hermes                  agentsec-openshell-sandbox   Running
openshell-cli-7f77d5c64-ch5s5    default                      Running
```

Inside, the first process is the supervisor, not the agent:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- ps -eo pid,user,args
```

Expected output:

```text
    PID USER     COMMAND
      1 root     /opt/openshell/bin/openshell-sandbox --workdir /sandbox
     32 sandbox  /bin/bash -l
     60 root     ps -eo pid,user,args
```

And the credential is a placeholder, present only for processes the supervisor starts:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'echo "$OPENAI_API_KEY"'
```

Expected output:

```text
openshell:resolve:env:v18428030930700489439_OPENAI_API_KEY
```

> [!NOTE]
> `oc exec` into the same pod shows `OPENAI_API_KEY` empty. The placeholder is injected into processes started through the supervisor (`openshell sandbox exec`, and the agent itself), not into the pod's environment. Look at the box from the inside.

### Step 3: Upload the agent's files and start the agent

The example agent reads its configuration from `/sandbox/hermes`. Render the files for this stage (model only, no tools yet) and upload the directory; its name matters, since the start script looks for `hermes`:

```sh
examples/hermes/prepare-files.sh --stage sandbox
openshell sandbox upload "$SANDBOX_NAME" out/hermes /sandbox
openshell sandbox exec --name "$SANDBOX_NAME" -- ls /sandbox/hermes
```

Expected output:

```text
stage sandbox: SOUL.md config.yaml hermes-env.sh
written to ./out/hermes
✓ Upload complete
SOUL.md
config.yaml
hermes-env.sh
```

`config.yaml` holds `api_key: ${OPENAI_API_KEY}`: a reference the agent expands inside the box, where that variable holds the placeholder. No key was written to disk anywhere. Now start the agent:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- start-hermes
```

Expected output:

```text
Hermes is up on 127.0.0.1:8080
```

### Step 4: Watch it be denied, and read why

Ask the agent something. From inside the box, its API is on the loopback:

```sh
openshell sandbox exec --name "$SANDBOX_NAME" -- sh -c 'curl -s -m 60 -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "content-type: application/json" \
  -d "{\"model\":\"hermes-agent\",\"messages\":[{\"role\":\"user\",\"content\":\"Say hello in five words.\"}]}"'
```

Expected output (abbreviated):

```text
{"choices": [{"message": {"role": "assistant", "content": "API call failed after 3 retries: Connection error."}, "finish_reason": "error"}], ...}
```

The agent could not reach the model. The supervisor's audit log says exactly why:

```sh
openshell logs "$SANDBOX_NAME" --since 5m --source sandbox | grep DENIED | tail -3
```

Expected output:

```text
[1796242203.436] [sandbox] [OCSF ] [ocsf] NET:OPEN [MED] DENIED /usr/bin/python3.12(313) -> <your-model-host>:443 [policy:- engine:opa] [reason:network connections not allowed by policy]
```

Every line names the binary, the destination, the policy that decided (`-` means none matched) and the reason. This is the shape of every denial you will read in this manual.

### Step 5: Open the first door - the model endpoint

One rule, applied to the running sandbox without a restart:

```sh
scripts/sandbox-policy-rules.sh model_endpoint "$MODEL_HOST" 443 $AGENT_BINARIES
```

Expected output:

```text
+ openshell policy update hermes --rule-name model_endpoint --add-endpoint <your-model-host>:443:full:rest:enforce --binary /usr/bin/python3 --binary /usr/bin/python3.12 --binary /usr/local/bin/hermes --wait
✓ Policy version 2 submitted (hash: e46aac453e96)
✓ Policy version 2 loaded (active version: 2)
```

Ask again, the same way as in Step 4. Expected output:

```text
Hello! How can I help?
```

And the audit log now shows the connection allowed by the rule you named, at both layers the proxy inspects:

```sh
openshell logs "$SANDBOX_NAME" --since 2m --source sandbox | grep ALLOWED | grep "$MODEL_HOST" | tail -2
```

```text
[...] NET:OPEN [INFO] ALLOWED /usr/bin/python3.12(313) -> <your-model-host>:443 [policy:model_endpoint engine:opa]
[...] HTTP:POST [INFO] ALLOWED POST http://<your-model-host>:443/v1/chat/completions [policy:model_endpoint engine:l7]
```

The real key was added to that request by the proxy; the agent sent the placeholder.

### Step 6: Expose the agent

The agent's API is on the sandbox's loopback. `service expose` publishes it through the OpenShell gateway, over the gateway's mTLS, under a hostname the gateway routes on:

```sh
openshell service expose "$SANDBOX_NAME" "$AGENT_PORT" openai
```

Expected output:

```text
✓ Exposed service openai on sandbox hermes -> 127.0.0.1:8080
  URL: https://default--hermes--openai.openshell.localhost:8080/
```

Nothing outside the box can use it yet without the client certificate; [Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}}) puts a relay in front of it.

## Verification

```sh
openshell sandbox list
openshell policy get "$SANDBOX_NAME"
```

Expected output:

```text
NAME    STATUS   ...
hermes  Ready    ...
Version:      2
Hash:         e46aac453e96...
Status:       Effective
Source:       sandbox
```

The reference copy of the policy at this point is `manifests/a4-sandbox/policy-after-chapter.json`; compare with `openshell policy get "$SANDBOX_NAME" --full -o json`.

## The policies, part 1: static rules fixed at creation

OpenShell calls these the **static** sections of a policy. They are read once, when the sandbox is created (`openshell sandbox create --policy ...`), and changing any of them means destroying and recreating the sandbox. The example did not pass a policy file, so it runs with OpenShell's defaults, captured in `manifests/a4-sandbox/policy-default.json`:

```sh
openshell policy get "$SANDBOX_NAME" --rev 1 --full -o json | jq '.policy | {filesystem_policy, landlock, process}'
```

Expected output:

```json
{
  "filesystem_policy": {
    "include_workdir": true,
    "read_only": ["/usr", "/lib", "/proc", "/dev/urandom", "/app", "/etc", "/var/log"],
    "read_write": ["/tmp", "/dev/null"]
  },
  "landlock": { "compatibility": "best_effort" },
  "process": null
}
```

| Section | What it decides | What the example uses |
| --- | --- | --- |
| `filesystem_policy` | Which directories the agent can read (`read_only`) and read-write (`read_write`). Any path not in either list does not exist for the agent. `include_workdir: true` adds the working directory (`/sandbox`) to `read_write`. | The default. The agent's files are uploaded into `/sandbox`, which is writable; the agent binary is under `/usr/local`, which is readable. That is why the example image installs Hermes system-wide and not under `/opt`. |
| `landlock` | How the Linux kernel enforces that list. `compatibility: best_effort` applies what the host kernel supports; `hard_requirement` refuses to start the sandbox if it cannot enforce every rule. | `best_effort`, the default. |
| `process` | The user and group the agent runs as inside the box, overriding what the compute driver would pick. | Not set. The agent runs as the image's `sandbox` user; `ps` above shows it. |

To change one of these, write a policy file and pass it at creation. For example, to let the agent write reports to a directory the image provides:

```yaml
# a policy file passed with: openshell sandbox create ... --policy reports-policy.yaml
filesystem_policy:
  include_workdir: true
  read_only: ["/usr", "/lib", "/proc", "/dev/urandom", "/app", "/etc", "/var/log"]
  read_write: ["/tmp", "/dev/null", "/reports"]
landlock:
  compatibility: best_effort
```

`openshell policy update` on a running sandbox leaves these sections alone: the kernel restrictions were set up before the agent started and cannot be loosened afterwards, which is the point of Landlock.

## The policies, part 2: dynamic rules changed while it runs

OpenShell calls these the **dynamic** sections. `openshell policy update` merges a change into the running sandbox; `openshell policy set` replaces the whole dynamic policy. A change takes effect without restarting the agent, though connections pinned to the previous policy generation are closed.

| Section | What it decides | What the example uses |
| --- | --- | --- |
| `network_policies` | Named rules: which `host:port` may be reached, with which `access` level, which `protocol` the proxy inspects it as, whether to `enforce` or only `audit`, and which `binaries` inside the box may use the rule. | `model_endpoint` (this chapter), `mcp_gateway` and `mlflow_tracing` (the next two chapters). `manifests/a4-sandbox/policy-end-of-section.json` holds all three. |
| `network_middlewares` | Optional, ordered transforms applied per destination host (for example redaction). | Not used by this manual. |

![Static and dynamic policy on a timeline](images/sandbox-policy-layers.svg)

The rule you added reads, in the policy:

```sh
openshell policy get "$SANDBOX_NAME" --full -o json | jq '.policy.network_policies.model_endpoint'
```

```json
{
  "binaries": [{"path": "/usr/bin/python3"}, {"path": "/usr/bin/python3.12"}, {"path": "/usr/local/bin/hermes"}],
  "endpoints": [{"access": "full", "enforcement": "enforce", "host": "<your-model-host>", "port": 443, "protocol": "rest"}],
  "name": "model_endpoint"
}
```

Each part of `--add-endpoint host:port:access:protocol:enforcement` does one thing:

* `host:port` is the only destination the rule opens. There is no wildcard in this manual on purpose.
* `access: full` allows every HTTP method and path on that destination. Finer rules (`--add-rest-rule host:port:METHOD:path_glob`) can allow or deny individual paths.
* `protocol: rest` makes the proxy inspect the traffic at layer 7: it terminates TLS, re-originates it, and sees method and path. That is what makes the `HTTP:POST ... engine:l7` audit line possible, and it is what later lets the proxy place a credential into a header. Without it the rule is a plain TCP allowance.
* `enforcement: enforce` blocks what the rule does not allow; `audit` would log and let it through, which is useful for discovering what an unfamiliar agent needs.
* `--binary` limits the rule to the named executables. Without it the door is open to every process in the box, including one an attacker talks the agent into spawning. The example names the agent's interpreter (both of its names) and its entrypoint.

Rules are inspected with `openshell policy get --full`, and every change is a new revision (`--rev N` shows an older one). The audit log names the rule that allowed each connection, so a door that is never used shows up as a rule name that never appears.

## Issue 1: `policy update --add-endpoint` with an existing rule name merges rather than replaces {#issue-1}

**Issue:** not yet filed; reproduced live and documented in this guide (`docs/upstream-issues/openshell-policy-update-merges-rule.md`). This may be intended behaviour; the gap is in the documentation.
**Status:** worked around by removing the rule first.

### Symptoms

Re-running `policy update --rule-name model_endpoint --add-endpoint ... --binary A` after a first run with `--binary B` leaves the rule with *both* binaries. A wrong path, once added, stays.

### Diagnosis

```sh
openshell policy get "$SANDBOX_NAME" --full -o json | jq '.policy.network_policies[].binaries'
```

### Workaround

```sh
openshell policy update "$SANDBOX_NAME" --remove-rule model_endpoint --wait
scripts/sandbox-policy-rules.sh model_endpoint "$MODEL_HOST" 443 $AGENT_BINARIES
```

> [!NOTE]
> The cost is a moment between the two commands in which the door is shut; connections in flight are closed.

## Next step

[Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) deploys the example's tool servers behind the MCP Gateway and opens the sandbox's second door.
