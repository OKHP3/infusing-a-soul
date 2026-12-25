# Claude repository doc audit closeout (2026-07-24)

Public-safe summary of a Claude (Cowork) thread. Not a transcript and not runtime authority.

## Request

Audit this repository: state purpose and architecture, assess `AGENTS.md` and `CLAUDE.md`, patch only weak sections, invent nothing.

## July result

Purpose judged CLEAR. No files changed by this thread. The report described a documentation and persona repository with a Python version audit and no application. That snapshot is superseded.

## Corrections, checked against git on 2026-12-24

| July claim | What git shows |
| --- | --- |
| Latest commit was the audit day | Latest then was ac4482a, dated 2026-07-22 |
| AGENTS.md needed no patch | Wrong. Its skills line named four kinds of skill while 16 skill folders and one eval folder existed |
| Six thread extraction platforms | Seven platform variants |
| CLAUDE.md change was uncommitted | True then. Committed later that day as c0f27d2 |

## Follow-up

On 2026-12-24 the stale Larry status bullet in `AGENTS.md` was corrected in pull request #26, which also adds this record. The live host was not checked.

## Method to reuse

Record the commit SHA audited. Take lifecycle from git log, not file times. Count folders and compare with the guide before calling it current.

See also `2026-10-26-repository-doc-audit-019f95df.md`, a separate Codex audit from the same day.
