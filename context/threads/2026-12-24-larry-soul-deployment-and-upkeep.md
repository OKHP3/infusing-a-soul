---
title: "Deploying and Maintaining the Larry Soul"
source_platform: "Claude (Cowork)"
source_dates: "2026-09-25 to 2026-12-24"
capture_mode: "session closeout, written from the session and current files"
retention_decision: "redacted"
generated_at: "2026-12-24"
artifact_type: thread-context-extract
---

# Deploying and Maintaining the Larry Soul

Historical record, not current runtime authority. The live files on the host win.

## What happened

| Date | Event |
|---|---|
| 2026-06-06 | Larry's soul files authored in this repository |
| 2026-09-25 | Audit found the live workspace still on stock OpenClaw templates. The authored soul had never been copied over |
| 2026-09-25 | Soul deployed, then rebuilt the same day on the OpenClaw 2026.9.6 templates |
| 2026-12-21 | Main model changed to Muse Glimmer 1.5 (64K context) |
| 2026-12-22 | All local agents moved to one shared skills library, OKHP3/skillz |

## Reusable lessons

1. **Authored is not deployed.** Documentation said the soul was in place for four months. Nobody had compared the live files with the source. Check by diffing the live workspace against `souls/<name>/workspace/`.
2. **Read the templates that ship with the installed version** (`docs/reference/templates/` in the package) before writing workspace files. The first deployment added a `TOOLS.md` that the installed version had already retired.
3. **Each file has one job.**

| File | Holds |
|---|---|
| `SOUL.md` | Voice, stance, tone modes |
| `IDENTITY.md` | Name, emoji, avatar path. The app reads these lines, so editing the file changes the app |
| `AGENTS.md` | Operating rules and a `## Tools` section. Sub-agents receive only this file, so rules that must survive delegation belong here |
| `USER.md` | Dated preference directives, 4,000-character budget. Private, never committed |
| `MEMORY.md` | Durable facts and decisions. Private, never committed |
| `memory/*.md` | Searched on demand, so long background costs no prompt space |

4. **Do not promise tools the agent cannot reach.** The June files told Larry to store memories in Qdrant. His sandbox has no network path to it, so the notes now say so.
5. **Loading every skill is not free.** The full library listing would use most of a 64K context. Load a small set and search the rest.
6. **Notes drift when models change.** Update the agent's own notes in the same step as the configuration.

## Open items

- Confirm the tone modes and trigger phrases in a fresh live session. Never tested.
- Confirm that memory search finds the background file.
- Phase 3 (persona as a skill) and Phase 4 (routing and relay tests) are still queued.

## Not preserved

Screen captures, approval prompts, private memory contents and host backups.
