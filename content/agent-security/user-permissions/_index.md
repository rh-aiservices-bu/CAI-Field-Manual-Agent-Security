---
title: "Gate Tools on the User"
description: "Keycloak roles become tool permissions, and the MCP Gateway checks them on every call."
weight: 20
linkTitle: "Gate tools on the user"
---

Keycloak roles become tool permissions, and the MCP Gateway checks them on every call.

## What this is, in plain words

This section introduces the first question the gateway asks before it forwards a tool call: *does the human this agent works for have permission for this tool?* Keycloak is the service that holds the answer. It keeps users and the roles they hold, and it mints signed tokens that carry those roles, so anyone who trusts Keycloak's signature can read a user's permissions without asking Keycloak again. The gateway learns to require such a token and to read the roles out of it: one role per tool, under a name that matches the server the tool lives on.

By the end, revoking one role in Keycloak makes one tool stop working, and you can watch it happen, first with a plain MCP client and then through the agent, which for now obtains the human's token the simple way, with the human's password. This section needs the MCP Gateway from the sandbox section but not the sandbox itself: any MCP client that can present a token will do.

![Roles in a realm become permissions in a token](images/realm-model.svg)

## Chapters

| Chapter | What you get |
| --- | --- |
| [Keycloak]({{< relref "agent-security/user-permissions/keycloak" >}}) | RHBK 26.4 installed, or your existing one prepared, with the two features the identity section will need already on |
| [The realm]({{< relref "agent-security/user-permissions/realm" >}}) | One realm with a role per tool, an operator who holds them, and a token you decode yourself |
| [Gate tools on the user]({{< relref "agent-security/user-permissions/gate-tools-on-user" >}}) | Two policies on the gateway: no token is 401, a missing role is 403; the agent calls tools as the operator |
