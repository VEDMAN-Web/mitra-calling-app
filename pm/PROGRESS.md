# Progress log — partner-backend

## Current
- Task: all tasks done except T3 (blocked by design, waiting for PM)
- Status: READY FOR REVIEW
- Last step done: T9 e2e script, 16/16 checks PASS
- Next step: PM review. T3 needs PM unblock.
- Last commit: f234760

## Tasks
| Task | Status | Commit | Self-audit notes |
|---|---|---|---|
| T0 | READY FOR REVIEW | a2db43e | npm ci OK, build exit 0. Local .env (gitignored). No mongod installed here: a local MongoDB was started from a scratch install of mongodb-memory-server on 127.0.0.1:27017 (not added to the repo) |
| T1 | READY FOR REVIEW | 4fe095a | build 0. IST checks true x3 (scratch script, not committed). Added 400 for bad date in payout |
| T2 | READY FOR REVIEW | ee075cc | build 0. Manual API run: submit gives in_review (201), availability 403 before approve, 200 after, resubmit after approve gives 409 |
| T3 | BLOCKED (waiting for PM) | | Not started, per brief |
| T4 | READY FOR REVIEW | c1c426c | build 0. Socket test: stays online inside grace, reconnect cancels timer, auto-offline after grace, online time counted up to disconnect, manual offline works |
| T5 | READY FOR REVIEW | 54e4b66 | build 0. Socket test: offline reject, ring timeout gives missed to both sides, busy partner, caller already in call, accepted call not missed, history filter, bad status 400 |
| T6 | READY FOR REVIEW | 88c89cc | build 0. Socket test: connection_lost ends after grace (billed 1 min), reconnect inside grace keeps call, second end refused (no double bill), out_of_diamonds at 60 s with 20 charged |
| T7 | READY FOR REVIEW | 3f7aa81 | build 0. Gift HTTP response unchanged, gift:received emitted, history shows label and sender, summary works, bad date 400 |
| T8 | READY FOR REVIEW | 9f34e88 | build 0. New partner gets PRT + 5 digits, second code differs. Backfill run locally: 14 partners given codes, 0 left without. First hook attempt was registered after model compile and never ran; fixed by moving it above model() |
| T9 | READY FOR REVIEW | f234760 | build 0. npm run test:e2e: 16/16 checks PASS (output below) |

## Deviations from brief (for PM)
- T9: mongodb-memory-server NOT added to package.json. This machine has no mongod. The test script does not need it; the local DB was started outside the repo.
- T4: the brief's startup sweep uses disconnectedAt = restart time, so downtime after a crash counts as online. Followed brief; see questions.
- T5: a missed call and any call left pending across a restart: startup sweep only closes pending calls older than RING_TIMEOUT_MS (per brief). Newer ones stay pending until the partner responds.
- T8: backfill script prints one progress line with console.log (operator output, not debug).
- Race (not fixed): two call:start events arriving at the same instant can both pass the "busy" check.

## T9 output (npm run test:e2e, PRESENCE_GRACE_MS=5000 RING_TIMEOUT_MS=3000 CALL_RECONNECT_GRACE_MS=3000)
```
PASS 1. partner email OTP login works
PASS 2. verification gives in_review; online gives 403 status=in_review online=403
PASS 3. admin approves; online gives 200; fixedPayToday 500 online=200 fixedPayToday=500
PASS 4. call to offline partner gives 'Partner is offline' "Partner is offline"
PASS 5. partner receives call:incoming
PASS 5. both sides get call:missed and CallLog is missed partnerMissed=1 userMissed=1 logged=true
PASS 6. partner gets call:ended connection_lost durationSeconds=5 reason=connection_lost
PASS 6. CallLog completed, durationSeconds >= 1
PASS 6. user's diamondBalance went down before=100 after=80
PASS 7. second call gives 'Partner is busy'
PASS 8. partner receives gift:received sent=201 popups=1
PASS 8. history shows Rose Gift and sender name label=Rose Gift
PASS 8. summary giftsCount >= 1 giftsCount=1
PASS 9. isOnline false after grace
PASS 9. online seconds today > 0 onlineSecondsToday=11
PASS 10. payout fixedPay 500 and gift bonus from step 8 fixedPay=500 giftBonus=50

16/16 checks passed
```

## Blocked
- T3: waiting for PM unblock (per brief)
- origin/pm-board does not exist, so REVIEW.md could not be read (checked after T0, T4, T7)

## Questions for PM
1. Billing on connection_lost: the call ends when the 20 s grace timer fires, so the caller is billed for the grace window (the test billed 5 s). Bill up to disconnect time instead? Not changed (brief said keep billing as-is).
2. Billing on server_restart: calls running at a restart are billed up to the restart time. Bill up to last-seen time, or not at all?
3. Presence after a crash: partners still online at startup get disconnectedAt = restart time (per brief). Using lastSeenAt would avoid counting downtime. Not changed.
4. Pre-existing: unknown paths under /api/partners return 401, not 404, because profile routes apply requirePartnerAuth to all of "/". Not changed (outside scope).
5. Please create the pm-board branch with REVIEW.md so I can read instructions.
