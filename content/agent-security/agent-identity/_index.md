---
title: "Attested Agent Identity"
description: "SPIFFE/SPIRE gives the sandbox a badge it cannot forge; Keycloak mints a token naming both the human and the agent; the gateway enforces the intersection."
weight: 30
linkTitle: "Attested agent identity"
---

SPIFFE/SPIRE gives the sandbox a badge it cannot forge; Keycloak mints a token naming both the human and the agent; the gateway enforces the intersection.

## What this is, in plain words

Think of an airport. A passport office issues passports; a border guard checks them. Nobody gets a passport by filling in a form that says "I am the ambassador" - the office looks at the person in front of it. SPIRE is a passport office for software: it looks at a pod (which node, which namespace, which ServiceAccount) and hands it a short-lived badge that says exactly that and nothing else. The badge cannot be copied to another pod, and it expires in minutes.

So far the gateway knows which *human* is allowed what, and the agent acts as that human by holding the human's credential inside the sandbox. This section gives the agent a badge of its own and uses it twice: the OpenShell gateway proves itself to Keycloak with its badge when it asks for a token on the human's behalf, and the sandbox proves itself with its badge when it finishes the exchange. Keycloak ends up issuing one token that names both - the human as subject, the agent as the party acting - and the gateway lets a call through only if **both** are allowed. The credential leaves the sandbox entirely: the supervisor places the token on the request at the door, and the agent never holds anything a prompt injection could leak.

![A badge for software](images/identity-big-picture.svg)

Three chapters, each adding one thing:

| Chapter | What you get |
| --- | --- |
| [SPIRE]({{< relref "agent-security/agent-identity/spire" >}}) | The passport office: SPIRE via Red Hat's operator, its public keys on a URL, and one badge fetched by hand |
| [Attested identity]({{< relref "agent-security/agent-identity/attested-identity" >}}) | The gateway and the sandbox hold badges; Keycloak trusts them; the agent's MCP token is minted by a two-stage exchange and never enters the box |
| [Enforce user and agent]({{< relref "agent-security/agent-identity/enforce-intersection" >}}) | One more predicate at the gateway; all four cases proven; what a revoked role does and when |

This is the part that brings the sandbox, the MCP Gateway and Keycloak together, so it needs the [sandbox section]({{< relref "agent-security/sandbox" >}}) and the [gate on the user]({{< relref "agent-security/user-permissions" >}}) in place. At the end, "who is calling this tool" has two answers, and both are checked on every call.
