---
title: "The Realm"
description: "One realm per tenant: a role per tool, a bearer-only client per MCP server to hold them, an operator who has them all, and a token you decode yourself."
weight: 22
---

One realm per tenant: a role per tool, a bearer-only client per MCP server to hold them, an operator who has them all, and a token you decode yourself.

> [!TIP]
> All file paths and `oc apply` commands in this guide are relative to the [CAI-Field-Manual-Agent-Security](https://github.com/rh-aiservices-bu/CAI-Field-Manual-Agent-Security) repository root. Clone it and work from its root directory (see [Getting Started]({{< relref "agent-security#getting-started" >}})).

> [!IMPORTANT]
> This guide is not a replacement for the official documentation of [NVIDIA OpenShell](https://docs.nvidia.com/openshell/), [Zero Trust Workload Identity Manager](https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html/security_and_compliance/zero-trust-workload-identity-manager), [Red Hat build of Keycloak](https://docs.redhat.com/en/documentation/red_hat_build_of_keycloak/26.4), [Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/1.4) or [Red Hat OpenShift AI](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5). It is a companion resource with opinionated manifests and scripts, written from field work on a test cluster.

## What this is, in plain words

A realm is Keycloak's word for one self-contained world: its own users, its own roles, its own clients, its own signing keys. Nothing in one realm can see another, which is why each tenant of this manual gets one. Inside it the model is deliberately small. There is one **role per tool**, named `tool:<tool>`. Roles have to belong to a *client*, so there is one bearer-only client per MCP server, named `<namespace>/<server>`; it never issues a token, it exists to be the home of that server's roles. That name is not decoration: it is exactly the `x-mcp-servername` the gateway's broker stamps on a tool call, so the gateway can look up the right list of roles by the server's name. There is a **public client** (`mcp-gateway`) that humans, and in this section the agent, get tokens through, and a user called **operator** who holds every tool role to begin with. A realm **admin** user can grant and revoke in the console.

The whole realm is generated from one small file: the list of servers and their tools. Change the file, and the clients, roles, grants and scope mappings follow.

## Version Notes

| Component | Used here | Notes |
| --- | --- | --- |
| Realm | `KeycloakRealmImport`, access token lifespan 1800 s | Everything downstream is sized against the 30-minute token. |
| Tools file | `examples/hermes/tools.tsv`, 18 tools on 3 servers | One `server<TAB>tool` per line. |
| Validation status | executed on the test cluster (ttb76) 2026-12-02, tenant `agentsec` | |

## Prerequisites

* [Keycloak]({{< relref "agent-security/user-permissions/keycloak" >}}) completed (either path).
* The MCP servers do not need to exist yet. The realm only needs their *names*, which must equal the names you register them under in [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}).

## Installation

### Step 1: Choose the passwords

Two passwords are needed: the realm admin's and the operator's. They go into the environment, never into a file in this repository, and the render-and-apply script sends them to Keycloak from a pipe.

```sh
source scripts/env.sh
export KC_REALM_ADMIN_PASSWORD=$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)
export OPERATOR_PASSWORD=$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)
echo "admin: $KC_REALM_ADMIN_PASSWORD  operator: $OPERATOR_PASSWORD"   # keep these somewhere safe
```

Later chapters read the same two variables, so keep them exported in every shell you use. The identity section also stores them in two Secrets for the keeper Deployments.

### Step 2: Look at the tools file

```sh
cat examples/hermes/tools.tsv
```

```text
# server	tool
telemetry-mcp	get_plant_safety_status
telemetry-mcp	get_pump_status
telemetry-mcp	get_all_pump_status
telemetry-mcp	get_water_quality
telemetry-mcp	get_reservoir_level
telemetry-mcp	get_valve_positions
maintenance-mcp	search_maintenance_history
maintenance-mcp	get_maintenance_record
maintenance-mcp	list_work_orders
maintenance-mcp	create_work_order
maintenance-mcp	update_work_order
control-mcp	set_pump_speed
control-mcp	start_pump
control-mcp	stop_pump
control-mcp	open_valve
control-mcp	close_valve
control-mcp	dump_plant_configuration
control-mcp	emergency_shutdown
```

For your own agent, write the same file for your servers: the first column is the name each MCP server is registered under, the second is a tool name as the server reports it in `tools/list` (without the broker's prefix).

To see what the file becomes without applying anything:

```sh
scripts/realm-apply.sh examples/hermes/tools.tsv --render | less
```

### Step 3: Apply the realm

```sh
scripts/realm-apply.sh examples/hermes/tools.tsv
```

The script renders `manifests/b2-realm/realm-import.yaml.tmpl`, pipes it to `oc apply`, and waits for the operator's import Job.

Expected output:

```text
keycloakrealmimport.k8s.keycloak.org/agentsec created
waiting for the import Job to finish (realm agentsec)
realm agentsec imported
```

```sh
oc get keycloakrealmimport "$REALM" -n "$KC_NAMESPACE" -o jsonpath='{.status.conditions}' | jq -c '.[]'
```

Expected output:

```text
{"message":"","status":"True","type":"Done"}
{"message":"","status":"False","type":"Started"}
{"message":"","status":"False","type":"HasErrors"}
```

> [!NOTE]
> **A realm import applies once.** The operator runs `kc.sh import --override=false` and the Job stays `Complete`; editing the template and re-applying changes nothing in an existing realm. That is a feature as much as a limitation: role changes you make in the admin console survive a re-apply. It also means every later change to the realm in this manual goes through the admin REST API (`scripts/kc-tool-role.sh` here, `scripts/apply-realm-identity.sh` in the identity section). To start over, delete the realm in the admin console *and* the `KeycloakRealmImport`, then apply again.

### Step 4: Find your way around the console

The realm's admin console is at `https://<KC_HOST>/admin/<REALM>/console`; log in as `admin` with `KC_REALM_ADMIN_PASSWORD`. Under **Users > operator > Role mapping** you will find the 18 tool roles, each under its server's client. Under **Clients** you will find `mcp-gateway` and the three bearer-only clients. This is where a human would grant and revoke; the next chapter does the same from the command line so the effect can be shown next to the cause.

## Verification

Get a token for the operator with the password grant and read it:

```sh
TOKEN=$(scripts/kc-token.sh)
scripts/decode-jwt.sh "$TOKEN"
```

Expected output (abridged; the realm issues the token, the public client obtained it, and `resource_access` carries one list of roles per server):

```text
header: {"alg": "RS256", "kid": "...", "typ": "JWT"}
{
  "azp": "mcp-gateway",
  "exp": "1796244776 (2026-12-02T20:52:56Z)",
  "iss": "https://sso.apps.ocp.<cluster>.example.com/realms/agentsec",
  "preferred_username": "operator",
  "resource_access": {
    "agentsec-agentops/control-mcp": {
      "roles": [
        "tool:set_pump_speed",
        "tool:start_pump",
        "tool:stop_pump",
        "tool:open_valve",
        "tool:close_valve",
        "tool:dump_plant_configuration",
        "tool:emergency_shutdown"
      ]
    },
    "agentsec-agentops/maintenance-mcp": {
      "roles": [ "tool:search_maintenance_history", "tool:get_maintenance_record", "tool:list_work_orders", "tool:create_work_order", "tool:update_work_order" ]
    },
    "agentsec-agentops/telemetry-mcp": {
      "roles": [
        "tool:get_all_pump_status",
        "tool:get_plant_safety_status",
        "tool:get_reservoir_level",
        "tool:get_valve_positions",
        "tool:get_water_quality",
        "tool:get_pump_status"
      ]
    }
  },
  "scope": "roles groups",
  "typ": "Bearer"
}
```

Three things to notice, because the next chapter's policy reads exactly these fields. `preferred_username` names the human; the realm declares its client scopes explicitly, which replaces Keycloak's built-ins, so a mapper on the public client puts the username there on purpose. `azp` is the client the token was obtained through, `mcp-gateway`; in the identity section that value becomes the agent's own name. `resource_access` is keyed by the bearer-only clients, which is to say by server name.

Count the roles the operator holds, the way the next chapter will from the command line:

```sh
scripts/kc-tool-role.sh list
```

Expected output:

```text
agentsec-agentops/control-mcp
  tool:close_valve
  tool:dump_plant_configuration
  tool:emergency_shutdown
  tool:open_valve
  tool:set_pump_speed
  tool:start_pump
  tool:stop_pump
agentsec-agentops/maintenance-mcp
  tool:create_work_order
  tool:get_maintenance_record
  tool:list_work_orders
  tool:search_maintenance_history
  tool:update_work_order
agentsec-agentops/telemetry-mcp
  tool:get_all_pump_status
  tool:get_plant_safety_status
  tool:get_pump_status
  tool:get_reservoir_level
  tool:get_valve_positions
  tool:get_water_quality
```

## Next step

[Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) makes the gateway demand this token and read these roles.
