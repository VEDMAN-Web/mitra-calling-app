# Progress log — partner-backend

## Current
- Task: T2
- Status: IN PROGRESS
- Last step done: T1 committed and pushed
- Next step: T2 step 1 (submitVerification sets in_review)
- Last commit: 4fe095a

## Tasks
| Task | Status | Commit | Self-audit notes |
|---|---|---|---|
| T0 | READY FOR REVIEW | a2db43e | npm ci OK, build exit 0. Local .env created (gitignored). No local mongod on this machine: T9 will need mongodb-memory-server |
| T1 | READY FOR REVIEW | 4fe095a | build exit 0. IST checks print true x3 (scratch script, not committed). Diff: istDay.ts (new), attendance.controller.ts, earnings.controller.ts. Added 400 for bad date in getPayoutSummary |
| T2 | IN PROGRESS | | |
| T3 | BLOCKED (waiting for PM) | | |
| T4 | TODO | | |
| T5 | TODO | | |
| T6 | TODO | | |
| T7 | TODO | | |
| T8 | TODO | | |
| T9 | TODO | | |

## Blocked
- T3: waiting for PM unblock (per brief)
- Note: origin/pm-board does not exist yet, so REVIEW.md could not be read (checked after T0)

## Questions for PM
- No pm-board branch on origin yet. Please create it with REVIEW.md, or tell me where to read instructions.
