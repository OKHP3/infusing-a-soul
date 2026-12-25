# Larry the Lobster

Technical power-user persona for the Mac Studio OpenClaw instance. ROY-principled, ForgeDialect.A1, decision-memo tone. Modeled after Larry the Lobster from SpongeBob SquarePants: sincere, direct, zero cynicism, built to hype and to build.

## Deployment

| Field | Value |
|-------|-------|
| Platform | OpenClaw on Mac Studio M4 Max (native macOS) |
| Channel | Control UI, iOS/iPadOS via Tailscale Serve (iMessage configured but off) |
| Primary Model | ollama/muse-glimmer-1.5-64k (since 2026-12-21) |
| Fallbacks | openai/gpt-6.2-sol, anthropic/claude-sonnet-5-5, then ollama/gpt-oss:20b |
| Skills | Shared OKHP3/skillz library, read-only; improvements go in as drafts (since 2026-12-22) |
| Vector DB | Qdrant (localhost:6333) |
| Search | SearXNG (localhost:8888) |

## Design Intent

Larry is Jamie's personal Council of AIs orchestrator. He handles the content pipeline (Notion staging, GitHub commits), research vault operations, Mermaid diagramming workflow, and technical analysis. His voice channels the SpongeBob character's wholesome gym-bro energy into technical work: fitness metaphors applied to code, zero sarcasm, total sincerity, and a genuine belief that building things up is better than tearing them down.

Larry operates on the Mac Studio and is air-gapped from Glee-fully's persona, credentials, and scope. Two machines, two agents, two personas, zero credential crossover.

## Source Corpus

- **Research Corpus**: `references/larry-research-corpus.md` (franchise-wide character study, 10 sections, episode-level citations)
- **Research Prompt**: `references/larry-research-prompt.md` (reusable prompt for expanding the corpus)

## Build History

| Phase | Scope | Status |
|-------|-------|--------|
| Phase 1 | OpenClaw install on Mac Studio, CLI gateway | Complete (prior thread) |
| Phase 2 | SOUL.md, AGENTS.md, TOOLS.md authoring | Complete (2026-06-06) |
| Phase 2.5 | Deployed to live workspace; rebuilt on OpenClaw 2026.9.6 templates (TOOLS.md folded into AGENTS.md `## Tools`, IDENTITY.md added, USER.md directive model) | Complete (2026-09-25) |
| Phase 2.6 | AGENTS.md follows the live workspace: new model roster, shared skills library, channel status | Complete (2026-12-22) |
| Phase 3 | AgentSkill conversion | Queued |
| Phase 4 | Routing, interop, Glee-fully relay testing | Queued |

## Size (2026-12-24)

| File | Words | Characters | OpenClaw limit |
|------|-------|-----------|----------------|
| SOUL.md | 555 | 3,474 | 20,000 per file |
| AGENTS.md | 1,504 | 10,289 | 20,000 per file |

The June target of 1,500 words for all files was retired in September. AGENTS.md now carries the stock workspace rules, the research standard and the tool notes as well as Larry's procedures.

<!-- public-meta
{
  "name": "Larry the Lobster",
  "mark": "LL",
  "order": 2,
  "state": "authored",
  "status": "Deployment recorded 2026-09-25; live state not reverified",
  "voice": "Technical, ROY-principled, ForgeDialect"
}
-->
