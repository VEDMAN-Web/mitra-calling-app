# Progress log — partner-backend

## Current
- Task: T8
- Status: IN PROGRESS
- Last step done: T7 committed and verified (gift:received, history, summary)
- Next step: T8 step 1 (add partnerCode to Partner model)
- Last commit: 3f7aa81

## Tasks
| Task | Status | Commit | Self-audit notes |
|---|---|---|---|
| T0 | READY FOR REVIEW | a2db43e | npm ci OK, build exit 0. Local .env (gitignored). Local MongoDB started with mongodb-memory-server from scratch dir on 127.0.0.1:27017 (no mongod installed) |
| T1 | READY FOR REVIEW | 4fe095a | build 0. IST checks true x3 (scratch script, not committed). Added 400 for bad date in payout |
| T2 | READY FOR REVIEW | ee075cc | build 0. Manual API run: submit=in_review(201), availability 403 before approve, 200 after, resubmit after approve=409. Also: unknown /api/partners/* paths return 401 (profileRoutes applies requirePartnerAuth to all of "/") — pre-existing, not changed |
| T3 | BLOCKED (waiting for PM) | | |
| T4 | READY FOR REVIEW | c1c426c | build 0. Socket test: stays online inside grace, reconnect cancels timer, auto-offline after grace, onlineSecondsToday counts to disconnect time (10s of a 10s session), manual offline works. Known edge: a session crossing IST midnight is counted to the day it started |
| T5 | READY FOR REVIEW | 54e4b66 | build 0. Socket test: offline reject, ring timeout -> missed to both sides, busy partner, caller already in call, accepted call not missed, history ?status filter and 400 |
| T6 | READY FOR REVIEW | 88c89cc | build 0. Socket test: connection_lost ends after grace (billed 1 min), reconnect in grace keeps call, second end refused (no double bill), out_of_diamonds ends at 60s with 20 charged |
| T7 | READY FOR REVIEW | 3f7aa81 | build 0. Gift HTTP response unchanged, gift:received emitted, history shows label/sender, summary works, bad date 400 |
| T8 | TODO | | |
| T9 | TODO | | |

## Blocked
- T3: waiting for PM unblock (per brief)
- origin/pm-board does not exist yet, so REVIEW.md could not be read (checked after T0, T4)

## Questions for PM
- Billing timing: connection_lost ends the call when the grace timer fires, so the caller is billed for the 20 s grace window. Should it bill up to disconnect time instead? (Brief said keep billing as-is, so not changed.)
- server_restart: calls running at restart are billed up to the restart time. Same question: bill up to last-seen time, or not at all?
- Presence after crash: partners still online at startup get disconnectedAt = restart time (per brief). Using lastSeenAt would avoid counting downtime. Not changed.
- No pm-board branch on origin yet. Please create it with REVIEW.md.
