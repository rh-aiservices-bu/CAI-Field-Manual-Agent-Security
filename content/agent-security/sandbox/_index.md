---
title: "Sandbox the Agent"
description: "NVIDIA OpenShell on OpenShift: the gateway, a sandbox with explicit file, kernel and network policy, credentials that never enter it, tools through one door, and the agent's own traces in MLflow."
weight: 10
linkTitle: "Sandbox the agent"
---

NVIDIA OpenShell on OpenShift: the gateway, a sandbox with explicit file, kernel and network policy, credentials that never enter it, tools through one door, and the agent's own traces in MLflow.

## What this is, in plain words

An AI agent is a program that decides, on its own, which commands to run and which services to call. Put one on an ordinary machine and it can reach anything that machine can reach, read anything it can read, and use every credential it holds. A sandbox is a box with a few labelled doors and a short list of what may happen inside: the agent can only leave through the doors you opened, only touch the files you allowed, only run the binaries you named - and the keys to the outside world stay in the hands of the box, not the agent. The agent is handed a placeholder; a supervisor swaps in the real key at the door.

This section builds that box with OpenShell and, chapter by chapter, gives the agent what it needs to be useful: a model to think with, a set of tools to act with, and a place to write its traces. At the end you have a working agent whose every reach is a decision you made, and that holds no secret of any kind.

![What the box allows](images/sandbox-section.svg)

## Chapters

| Chapter | What you get |
| --- | --- |
| [Operators]({{< relref "agent-security/sandbox/operators" >}}) | The four operators this section needs, pinned to tested versions, approved only from a list |
| [Platform]({{< relref "agent-security/sandbox/platform" >}}) | The running services behind them, and the network rule that makes the gateway the only door to the tools |
| [The OpenShell gateway]({{< relref "agent-security/sandbox/openshell-gateway" >}}) | OpenShell installed; the model key stored where the agent cannot read it |
| [Sandbox the agent]({{< relref "agent-security/sandbox/sandbox-the-agent" >}}) | The agent in a box: what makes it a sandbox, the first door, and the two kinds of policy that decide what the box allows |
| [Tools through one door]({{< relref "agent-security/sandbox/tools-through-the-gateway" >}}) | The example tool servers behind the MCP Gateway, the side door closed; the agent calls tools |
| [The agent's own traces]({{< relref "agent-security/sandbox/trace-the-agent" >}}) | One MLflow trace per turn, through a relay the box can trust |
| [Connect a UI]({{< relref "agent-security/sandbox/connect-a-ui" >}}) _(optional)_ | A browser console talking to the sandboxed agent |

## Before you begin

[Before You Start]({{< relref "agent-security/before-you-start" >}}) installs the tools, derives the names and explains the vocabulary. Every chapter here was executed on the test cluster except the two that create cluster singletons (Operators, Platform), whose manifests were compared with the live objects; each chapter's Version Notes says which.
