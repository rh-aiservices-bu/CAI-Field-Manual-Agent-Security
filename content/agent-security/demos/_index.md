---
title: "Demos"
description: "Scripted walkthroughs that show the result to someone else in a few minutes."
weight: 90
linkTitle: "Demos"
---

Scripted walkthroughs that show the result to someone else in a few minutes.

## What this is, in plain words

Each demo is a short script plus the words to say while it runs. They use only the manual's own scripts, so what the audience sees is exactly what the chapters built, and every claim is read from the component that made the decision (Authorino, the gateway's access log, MLflow), never from the agent's sentence.

> [!NOTE]
> **Status.** Every step in both demos was run by hand during validation (see `docs/validation/ttb76/`). The scripts stitch those steps together and have **not yet been run as a whole**.

## Before any demo

```sh
source scripts/env.sh
source examples/hermes/env.sh
source scripts/openshell-via-pod.sh          # Pod variant
export KC_REALM_ADMIN_PASSWORD=...           # revoke-and-deny only
```

Both demos assume the identity section is complete: the sandbox runs with the `mcp` provider, the intersection policy is enforced, and the role watch is running.

## Demo 1: revoke and deny (about 3 minutes)

```sh
demo/revoke-and-deny.sh
```

What it does, and what to say:

1. **Asks the agent a question that needs a tool** and shows the answer. *"The agent reads the plant through the gateway, as the operator, as itself."*
2. **Revokes one tool role from the operator in Keycloak** with `scripts/kc-tool-role.sh revoke`. *"One click in the identity server. Nothing on the agent changes."*
3. **Waits for the role watch** and shows its log: re-stamp, agent restart, within seconds. *"The platform noticed. The cached token is gone."*
4. **Asks again, a different question text** (the agent answers identical questions from history). Shows Authorino's `PERMISSION_DENIED` and the gateway's `403` on the `mcps` hop. *"Refused at the door. Not by the agent, by the gateway, with a record."*
5. **Grants the role back** and asks once more. *"And back. No restart of anything but the agent's tool list."*

What the audience should take away: the agent never held a credential, the decision was made where the token was verified, and revocation took effect on the next call.

## Demo 2: the provenance chain (about 3 minutes)

```sh
demo/provenance-chain.sh
```

1. **One question, one tool call.**
2. **The gateway's own record:** the `AGENT-ACTOR` access-log line, with `actor={"chain":[{"role":"subject","sub":"operator"},{"role":"agent","sub":"spiffe://.../...-openshell-sandbox"}], ...}`. *"Who asked, which agent, which tool, verified by the thing that checked the token."*
3. **The same facts inside the agent's trace in MLflow:** the trace for that turn, with the span `gateway verified: <tool>` nested under the agent's own `tool.*` span. *"One tree: what the agent did, and who it did it for."*

What the audience should take away: provenance is written once, by the gateway, and lands where the agent's own trace lives, so one place answers both questions.

## Next step

[Cleanup]({{< relref "agent-security/cleanup" >}}) removes the tenant; the [Reference]({{< relref "agent-security/reference" >}}) explains every term the demos used.
