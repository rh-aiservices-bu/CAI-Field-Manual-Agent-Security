---
title: "Bring Your Own Agent"
description: "What to replace from the Hermes example to run your own agent through this manual, and what stays exactly as it is."
weight: 92
---

What to replace from the Hermes example to run your own agent through this manual, and what stays exactly as it is.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

Nothing in `manifests/` or `scripts/` knows about Hermes. Everything the worked example owns lives in `examples/hermes/`, and the manual reads it through a handful of variables. To run your own agent, copy that directory, change the values, and meet five small contracts. This page lists them.

## What stays

* Every manifest, every script, both provider profiles, the realm template, the policies, the relays, the keepers, the collector and the stitcher. None of them names the example.
* The OpenShell gateway and its CLI pod. The agent image changes; the gateway does not.
* The MCP Gateway and the way servers are registered. Your MCP servers need only to speak streamable-HTTP MCP on a Service in the namespace.

## What to replace: `examples/<yours>/`

Copy `examples/hermes/` and change:

| File | What to change |
| --- | --- |
| `env.sh` | `SANDBOX_NAME`; `AGENT_IMAGE`; `OPENSHELL_CLI_IMAGE` (keep it if you keep OpenShell 0.0.116); `AGENT_BINARIES`: the absolute paths of the processes that may use the network doors (your interpreter and your entrypoint); `AGENT_PORT`: the port your agent's API listens on inside the sandbox; `MCP_SERVERS` and the image variables if you bring your own servers; `AGENT_RESTART_CMD`: what the role watch runs in the sandbox to make the agent re-list its tools, or empty |
| `tools.tsv` | one `server<TAB>tool` per line: the realm's roles, the operator's grants and the agent's delegable scopes all derive from it |
| `files/` | whatever your agent needs uploaded: its config, its environment, its exporter config. The templates are Hermes-shaped; write yours |
| `prepare-files.sh` | render your files for the four stages (see below). Keep the `--stage` names so the chapters' commands still read true |
| `manifests/` | your MCP servers (one `MCPServer` each, or plain Deployments) and your UI, if any |
| `register-tools.sh` | the names, prefixes and hints of your servers, passed to `scripts/mcp-register.sh` |
| `image/` | your Containerfile, if you build an image |

## The five contracts

### 1. The sandbox: binaries and files

OpenShell's default filesystem policy lets the sandbox read `/usr`, `/lib`, `/etc`, `/app` and write `/sandbox` and `/tmp`. Install your agent under `/usr/local` so the interpreter and entrypoint are readable and executable, and keep its home under `/sandbox`. The network rules are per binary: `AGENT_BINARIES` must list every executable that opens a connection to the model, the gateway or the relay (for Python agents, both `/usr/bin/python3` and the versioned path).

`sandbox upload <sandbox> <local dir> /sandbox` lands the directory under `/sandbox/<its name>`; a start script in the image (Hermes' is `start-hermes`) reads it from there. Yours can be anything you run with `openshell sandbox exec`.

### 2. The model: one environment variable

OpenShell delivers the model key to processes started through `sandbox exec` as `OPENAI_API_KEY=openshell:resolve:env:...`, and the proxy swaps that placeholder for the key on requests to the model host. Your agent must read the key from the environment, or from a config value that expands `${OPENAI_API_KEY}`, and must send it only to that host. Any OpenAI-compatible client does this already.

### 3. The MCP client: a bearer, or nothing

* In the sandbox section the gateway is open: the client needs no token.
* In the gate-on-the-user section the client must send `Authorization: Bearer <token>` from a password grant, and refresh it inside 30 minutes. Hermes' image carries a refresher; yours needs the equivalent, or a client that does OAuth itself.
* In the attested section the proxy **places** the header on requests to the MCP Gateway, whatever your client sends. A client that sends nothing is fine. A client that insists on sending something can send any marker.

Your client must also handle a JSON-RPC 403 as a denial rather than a transport failure; the standard Python SDK before 2.x did not (modelcontextprotocol/python-sdk#2110), which is why the example image carries a patched `mcp`.

### 4. Tracing: an OTLP exporter pointed at the relay

Your agent (or a plugin in it) exports OTLP/HTTP traces to `http://mlflow-relay.<namespace>.svc.cluster.local:8788/v1/traces` with three headers: `Authorization: Bearer <the agent-tracing token>`, `X-MLflow-Workspace: <namespace>`, `x-mlflow-experiment-id: <id>`. Plain HTTP, because the sandbox's proxy cannot verify MLflow's service-CA certificate. For the provenance stitcher to nest the gateway's span under your tool call, name your tool spans so they **end with the tool name** (`tool.mcp_gateway_telemetry_get_pump_status` in the example); otherwise the gateway span attaches to the trace root.

### 5. Sessions: vary the question

If your agent keeps conversation history across requests (Hermes derives a session from the first user message), a repeated question may be answered from history without a tool call. The chapters append a request number to every question for that reason.

## Checklist

1. `source scripts/env.sh; source examples/<yours>/env.sh`
2. `scripts/preflight.sh` passes
3. The sandbox section runs through with your image and your `--stage` files
4. `scripts/mcp-call.sh list` shows your tools behind the gateway
5. `scripts/realm-apply.sh examples/<yours>/tools.tsv` creates roles that match `x-mcp-toolname` (the tool name **without** the prefix)
6. Every denial you demonstrate is read from Authorino's log or the gateway's 403, not from the agent's sentence
