---
title: "Verified Provenance"
description: "The gateway's decision - who asked, which agent, which tool - lands inside the agent's own trace in MLflow."
weight: 40
linkTitle: "Verified provenance"
---

The gateway's decision - who asked, which agent, which tool - lands inside the agent's own trace in MLflow.

## What this is, in plain words

Authorisation answers yes or no. Provenance answers *who*: which human, which agent, which tool, for every action that was allowed. The answer has to come from the component that actually verified the token. An agent's own trace says what the agent *believes* it did, and an agent that has been talked into something will write that down just as confidently.

Think of a customs stamp. The traveller's own diary is not evidence; the stamp the officer puts in the passport at the border is. This section makes the gateway stamp every allowed call with the verified human and agent, keeps that stamp in a durable log, and threads it into the agent's own trace, so one tree in MLflow shows both what the agent did and who it did it for, with the second part signed by the gate rather than the agent.

| Chapter | What you get |
| --- | --- |
| [The verified actor in MLflow]({{< relref "agent-security/provenance/verified-actor" >}}) | One header written at the gate, one access-log line per call, and the gateway's span nested under the agent's tool span in MLflow |

It needs the [agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) from the sandbox section and the [gate]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) from the user section. With [attested identity]({{< relref "agent-security/agent-identity" >}}) in place the agent named in the stamp is the sandbox's SPIFFE ID; without it, the stamp still records the human and whichever client obtained the token. At the end, every tool call in MLflow carries a verified answer to "who".
