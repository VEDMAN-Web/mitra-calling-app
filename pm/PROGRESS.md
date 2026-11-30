# Progress log — partner-backend

## Current
- Task: review round 3 (PM review v3, reviewed fa77492)
- Status: READY FOR REVIEW
- Last step done: all 6 review items committed, e2e 21/21 PASS
- Next step: PM review
- Last commit: f9c253e

## Tasks
| Task | Status | Commit | Self-audit notes |
|---|---|---|---|
| T0 | APPROVED (PM) | a2db43e | build 0. Local .env (gitignored). No mongod on this machine; local DB from scratch mongodb-memory-server (not in repo) |
| T1 | APPROVED (PM) | 4fe095a | build 0. IST checks true x3 |
| T2 | READY FOR REVIEW | 3effe04 (+ee075cc) | Review item 1 done: uploads deleted on 404 and 409 in submitVerification. Earlier manual run: in_review, 403 before approve, 200 after, 409 on resubmit |
| T3 | READY FOR REVIEW | ad9ca35 | isVip: true on the 3 Partner.create calls in auth.controller.ts (guest, phone, email). Nothing else |
| T4 | READY FOR REVIEW | eadf3b6 (+c1c426c) | Review item 2: online with no socket schedules the grace timer (e2e 3b PASS). Review item 4.5: startup sweep uses lastSeenAt. e2e 9 PASS |
| T5 | READY FOR REVIEW | 6b96886 (+54e4b66) | Review item 5: startup marks ALL pending calls missed. Not in e2e; checked by reading only |
| T6 | READY FOR REVIEW | eadf3b6 (+88c89cc) | Review item 4: heartbeat every 60 s (src/shared/services/heartbeat.service.ts) sets lastActiveAt on ongoing calls and lastSeenAt on connected partners. endOngoingCall takes endedAt (clamped to acceptedAt). connection_lost bills to lostAt (disconnect). server_restart bills to lastActiveAt ?? acceptedAt. e2e 6 PASS (durationSeconds 2, no double billing) |
| T7 | READY FOR REVIEW | d1dca31 (+3f7aa81) | Review item 6: PARTNER_INR_PER_GIFT_DIAMOND = 0.05 (placeholder, only definition). PartnerTransaction.amountInr. bonusInrOf / BONUS_INR_EXPRESSION helpers (src/common/utils/giftBonus.ts). Dashboard giftBonusToday + totalPayoutToday, payout giftBonus + totalPayout in rupees, gift:received and history use bonusInr, summary returns giftDiamondsTotal + bonusTotalInr, sharePercent removed. sendGift HTTP response unchanged. e2e 8 and 10 PASS |
| T8 | APPROVED (PM) | 9f34e88 | |
| T9 | READY FOR REVIEW | f9c253e (+f234760) | New checks added: 3b, 6 billing to disconnect, 6 no double billing, 8 bonusInr 5, 8 dashboard +5, 10 totalPayout 505. npm run test:e2e: 21/21 PASS |

## Not covered by e2e (checked by reading only)
- server_restart billing (bills to lastActiveAt)
- startup marking all pending calls missed (item 5)
- Review item 1 upload cleanup (type check only)

## Deviations / notes
- Heartbeat interval is 60 s, so after a crash the billed end is at most 60 s before the crash.
- PARTNER_INR_PER_GIFT_DIAMOND = 0.05 is a placeholder for Vedant's final number.
- Known race (not fixed): two call:start at the same instant can both pass the busy check.
- Backfill script prints one progress line with console.log (operator output).

## T9 output (npm run test:e2e, PRESENCE_GRACE_MS=5000 RING_TIMEOUT_MS=3000 CALL_RECONNECT_GRACE_MS=3000)
```
PASS 1. partner email OTP login works
PASS 2. verification gives in_review; online gives 403 status=in_review online=403
PASS 3. admin approves; online gives 200; fixedPayToday 500 online=200 fixedPayToday=500
PASS 4. call to offline partner gives 'Partner is offline' "Partner is offline"
PASS 3b. online with no socket -> isOnline false after grace isOnline=false
PASS 5. partner receives call:incoming
PASS 5. both sides get call:missed and CallLog is missed partnerMissed=1 userMissed=1 logged=true
PASS 6. partner gets call:ended connection_lost durationSeconds=2 reason=connection_lost
PASS 6. CallLog completed, durationSeconds >= 1
PASS 6. billed up to the disconnect, not the grace window durationSeconds=2
PASS 6. no double billing: second end refused "Call has already ended"
PASS 6. user's diamondBalance went down before=100 after=80
PASS 7. second call gives 'Partner is busy' "Partner is busy"
PASS 8. partner receives gift:received sent=201 popups=1
PASS 8. gift:received and history show bonusInr 5 for a Rose popup=5 history=5
PASS 8. history shows Rose Gift and sender name label=Rose Gift
PASS 8. dashboard giftBonusToday rises by 5 before=0 after=5
PASS 8. summary giftsCount >= 1 giftsCount=1
PASS 9. isOnline false after grace
PASS 9. online seconds today > 0 onlineSecondsToday=11
PASS 10. payout in rupees: fixedPay 500, giftBonus 5, totalPayout 505 fixedPay=500 giftBonus=5 totalPayout=505

21/21 checks passed
```

## Blocked
- none

## Questions for PM
- None open from review v3. Answers in review were applied.
