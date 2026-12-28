# Corpus Architecture, Flywheel, and Article Plan

Copied from the project's working notes in Notion on December 26, 2026, so this repository doesn't depend on Notion. Edit this file first; the Notion page is the replica.

> Local AI is generic until you feed it your thinking. This project documents the RAG stack, corpus architecture, and flywheel that make a local model know you, privately, permanently, and without tying you to one subscription.

This is the design record. It isn't evidence that a corpus has been ingested or that a service is running. Current state is in [status and next steps](story/05-status-and-next.md).

## The stack

Qdrant, nomic-embed-text, Open WebUI, and Ollama on Apple Silicon. Dated versions and routing are in the [architecture record](story/04-architecture.md) and the [technology inventory](technology-inventory.md).

## Front matter standard

The template for Markdown artifacts that may enter the corpus:

```yaml
---
title: ""
project: ""
brand: "OverKill Hill P³"
github_repo: ""
source_page: ""
status: "draft | review | published | archived"
last_updated: "YYYY-MM-DD"
tags: []
audience: "practitioner | executive | general"
rag_eligible: true
---
```

- `rag_eligible: false` excludes a file from ingest without deleting it. It is the governance gate.
- `source_page` replaces the page ID field in the original template. It holds the title of the page an artifact came from, with the copy date. It never holds a private link or page ID.
- `github_repo` uses the short form, `OKHP3/repo-name`.
- `tags` drives future filtering in the ingest script.

## Compartmentalization walls

One knowledge base per repository, with front matter as provenance. The governance comes before the content.

| Content category | RAG eligible | Notes |
| --- | --- | --- |
| Brand content | Yes | Core corpus |
| Technical infrastructure docs | Yes | Stack, scripts, configs |
| Article drafts | Yes | Writing in progress |
| Employer content | **Never** | Hard firewall, no exceptions |
| Personal finances and family | **Never** | Stays in private storage |
| Personal health and legal | **Never** | Never touches the AI stack |

## The flywheel

```text
Frontier model produces high-quality synthesis
        ↓
Saved as Markdown in the matching repository
        ↓
Monthly: Markdown files re-ingested to Qdrant
        ↓
The local agent queries the updated corpus in later sessions
        ↓
The local model responds with accumulated knowledge, not just training data
        ↓
Better outputs are saved back, and the cycle continues
```

The original design exported from Notion each month. The working notes can still start there, but the repository copy is what gets ingested.

## Operating rules

Recovered from the May 31, 2026 design session that started this project. They were drafted by an AI assistant as part of the original foundation and never merged. Treat them as proposed rules. Nothing here has been run.

### What to capture

| Capture | Skip |
| --- | --- |
| New frameworks or mental models | Single-question factual lookups |
| Architecture decisions with the reasoning | Exploratory chats with no durable output |
| Article drafts or significant prose | Debugging with no general pattern |
| Reference content: tables, matrices, checklists | Anything already documented in the corpus |

### When to re-ingest

| Re-ingest now | Wait for the monthly run |
| --- | --- |
| A repository joins the corpus | Typo fixes and minor edits |
| An article reaches `status: published` | Status-only changes |
| A significant architecture decision is documented | Front matter changes with no content change |
| A session produces synthesis worth keeping | |

### Keeping the corpus clean

1. **No duplicates.** Each synthesis lives in one repository's knowledge base.
2. **Front matter is mandatory.** A file with no front matter stays out.
3. **Archive, don't delete.** Outdated content gets `status: archived` and `rag_eligible: false`.
4. **The walls hold.** The excluded categories above have no one-time exceptions.
5. **Quality beats volume.** Fifty files of real synthesis beat five hundred files of chat logs.

### Monthly job, designed but not built

First Sunday of the month at 02:00 local time: pull each corpus repository, ingest eligible files, compare vector counts before and after, and log the date, repositories, file counts, and failures. A failure in one repository is logged and the run continues. On macOS the design calls for `launchd`.

After any ingest, ask a question whose answer is in a known file and confirm the response cites it.

### Open decision

The original drafts disagreed on a file whose front matter omits `rag_eligible`. One treated it as excluded, the other defaulted to included. Excluded is the safer choice and fits a governance gate. It needs an owner decision before an ingest script is written.

The ingest script named in the outline below, `okh-rag-ingest.py`, is not in this repository. Don't recreate it from its filename and present it as the original.

## Article outline

Two-act structure. The how earns the why.

### Act 1: The How

1. **The Problem With Generic AI.** It's brilliant and it doesn't know you. Context resets, subscriptions expire, and your thinking lives on someone else's server.
2. **What RAG Actually Does.** The plain-language mechanism: embeddings, retrieval at inference, no fine-tuning. The 90-second version for practitioners.
3. **The Stack (Exact, No Hedging).** What each piece does and why this combination.
4. **The Corpus Architecture.** One knowledge base per repo, front matter as provenance, compartmentalization walls.
5. **The Ingest Pipeline.** The Python script, the API key, the first run, and what "working" looks like.
6. **The Flywheel Mechanism.** Synthesis, saved Markdown, re-ingest, a better local model, repeat.

### Act 2: The Why

1. **Your Thoughts, Your Model.** The corpus is the asset, not the model. What you're actually building is a persistent external intelligence that compounds.
2. **Sovereignty Over Your Own Thinking.** Subscription-agnostic, server-agnostic, vendor-agnostic. You own this even if every frontier API goes dark tomorrow.
3. **The Infusion.** What it means to give AI a piece of you. Not training data, not fine-tuning. Accumulated judgment made retrievable.
4. **The Compounding Payoff.** Why day 180 looks nothing like day 1. Why the person who started six months ago can't be caught.
5. **The Hard Close.** One line. The thing you're building isn't a tool. It's a record of how you think.

## Related projects

| Project | Concern |
| --- | --- |
| Mac Studio Local AI Workbench | Compute: models, benchmarks, storage |
| SHOAL | Pattern: one shared server, many client devices |
| Infusing a Soul | Persona: the voice layer |
