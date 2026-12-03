---
title: "Experimental"
description: "Capabilities that are built but not fully verified. Read the hazards before trying any of them."
weight: 70
linkTitle: "Experimental"
---

Capabilities that are built but not fully verified. Read the hazards before trying any of them.

## What this is, in plain words

The chapters of this manual describe things that were run and seen to work. The pages in this section describe things that work in part: code that exists and is published, with one half proven on a cluster and the other half not. Each page says exactly which part was proven, which was not, and what can go silently wrong if you deploy it anyway. Nothing here is a step in the manual's path; everything here is a direction the manual could grow in.

| Page | What it would add | Proven | Not proven |
| --- | --- | --- | --- |
| [Per-tool token minting]({{< relref "agent-security/experimental/per-tool-tokens" >}}) | one token per tool call, carrying only that tool's role | the gateway and CLI half (profile validation, storage, export) | the supervisor selecting the per-tool credential at egress |
