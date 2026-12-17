# Progress log — partner-backend

## Current
- Task: Agora Publisher (fake partner calls) — FEAT-001 + FEAT-002
- Status: READY FOR REVIEW
- Last step done: FEAT-002 (fake call orchestration + socket integration)
- Next step: PM review
- Last commit: feat: add fake partner call orchestration and socket integration (FEAT-002)

## Agora Publisher feature (fake partner calls)
| File | Action | Notes |
|---|---|---|
| `src/common/utils/agora.ts` | Modified | Added `PUBLISHER_UID` constant and `generatePublisherToken()` (FEAT-001) |
| `src/shared/services/agoraPublisher.service.ts` | Created | Agora Media Pull REST client: `startPublisher`, `stopPublisher`, `stopAllPublishers` (FEAT-001) |
| `src/shared/services/fakePartnerCall.service.ts` | Created | Fake call orchestration: `startFakePartnerCall`, `stopFakePartnerCall`, `stopAllFakePartnerCalls` (FEAT-002) |
| `src/sockets/calls.socket.ts` | Modified | Added `!partner.isReal` branch in `call:start`; added `stopFakePartnerCall` in `call:end` (FEAT-002) |
| `src/server.ts` | Modified | Added `stopAllFakePartnerCalls()` after `endAllOngoingCallsOnStartup` in startup chain (FEAT-002) |
| `.env.example` | Modified | Documented `AGORA_CUSTOMER_KEY`, `AGORA_CUSTOMER_SECRET`, `AGORA_PUBLISHER_UID`, `AGORA_REGION` |

### New environment variables
| Variable | Default | Purpose |
|---|---|---|
| `AGORA_CUSTOMER_KEY` | (required) | Agora Console RESTful API Customer ID |
| `AGORA_CUSTOMER_SECRET` | (required) | Agora Console RESTful API Customer Secret |
| `AGORA_PUBLISHER_UID` | `999999` | UID for the cloud player in the Agora channel |
| `AGORA_REGION` | `na` | Media Pull region: na / ap / eu / cn |

### Architecture
- **Media Pull REST API** (Agora cloud player): POST to inject a Cloudinary HTTPS video URL as a live Agora channel participant. No FFmpeg. No new npm packages.
- Publisher UID (`999999`) is well below any `uidFromId`-derived UID, ensuring no collision with real users.
- Billing preserved exactly: `registerCallJoin(io, callId, 'partner')` is called server-side in `startFakePartnerCall`, arming the billing engine without a real partner socket.
- Fake partner `call:start` skips the ring flow: `CallLog` is created directly as `status:'ongoing'` with `acceptedAt` set.

### Files NOT changed
- `src/shared/services/call.service.ts` — billing engine unchanged
- `src/user/controllers/calls.controller.ts` — agora-token endpoint unchanged
- `src/user/controllers/discover.controller.ts` — fallback video API unchanged
- `src/models/*` — no schema changes
- Routes, middleware, authentication files — unchanged

### Verification commands
```bash
npm run build          # must produce zero TypeScript errors
npm run test:e2e       # must show 36/36 checks passed
npm run test:unit      # must show all unit checks passed
```


## Phase 2 tasks
| Task | Status | Commit | Self-audit notes |
|---|---|---|---|
| P1 Calls in chat | READY FOR REVIEW | 0a682f0 | Message status "missed" added. postSystemCallMessage (no read markers touched). Posted after: ring timeout (missed), decline (declined), caller cancel while pending (missed), answered end (answered + duration). Caller-cancel keeps CallLog status "declined" (as before); only the chat message says missed. e2e 7b PASS |
| P2 Notifications | READY FOR REVIEW | 355fe93 | Model with partnerId+createdAt index. notifyPartner never throws; emits notification:new. Triggers: approve, reject, ring-timeout missed call, gift. GET /partners/notifications, POST /partners/notifications/read. e2e 3, 7b, 8, 10 PASS |
| P3 Block and report | READY FOR REVIEW | 3a362e4 | Block (unique index), Report (reason enum, note max 500). Partner: blocks GET/POST/DELETE, reports POST. Admin: GET /admin/reports?status, POST /admin/reports/:id/resolve. Enforcement: call:start, message:send, sayHello (403), sendGift (403), partner chat list. Fake User endpoints untouched. e2e P3 PASS (9 checks) |
| P4 OneSignal push | READY FOR REVIEW | b9c6f5a | sendPushToPartner with 5 s timeout, never throws, key never logged. Off when env unset (one startup log line). Push on call:incoming (high priority), every notifyPartner, offline chat messages. Unit check: body external_id = [partnerId], no key in logs, network error does not throw. ONESIGNAL_* placeholders in .env.example |
| P5 Google login | READY FOR REVIEW | ac45451 | google-auth-library ^11.3.4 (same major as googleapis). POST /partners/auth/google. 503 when GOOGLE_PARTNER_CLIENT_IDS unset. Match by googleId, then email (saves googleId). Creates VIP partner. Invalid or unverified: 401. Email linked to another googleId: 401. setGoogleVerifierForTests seam. Unit check 5/5 |
| P6 Finish | READY FOR REVIEW | 57372be (v6 fixes: see below) | npm run test:e2e 36/36. npm run test:unit 9/9. npm run build 0 errors. README: env names, socket events, OneSignal login requirement |

## Review v6 fixes
1. Unhandled rejection: pushNewMessageIfPartnerOffline now wraps its body in try/catch and logs (same pattern as notifyPartner).
   Every "void <asyncFn>(...)" in src/ checked, and each one catches its own errors:
   - heartbeatOnce: each DB call in its own try/catch
   - sendPushToPartner (2 call sites): body in try/catch, never throws
   - partnerConnected, partnerDisconnected: try/catch around DB calls
   - onActorLostConnection: whole body in try/catch
   - pushNewMessageIfPartnerOffline: fixed in this round
2. README: call:accepted and call:declined removed from the partner app event list (they go to the user only).

## Earlier phases
- Phase 1 (T0 to T9): APPROVED by PM in review v3 (T3 unblocked and done, review round fixes applied). See git log.

## Notes / deviations
- P1: caller cancelling a ringing call keeps CallLog status "declined" (unchanged); the chat shows "Missed call" (per PM instruction).
- P2: notifications and push use the same record; push is fire-and-forget (void), so a slow OneSignal never delays the action.
- P3: sayHello for a guest user still returns the existing "Please log in" 403 first; the block check comes after it. Not covered by e2e (guest user cannot say hello).
- P4: unit checks stub fetch; no real OneSignal call was made (no keys).
- P5: no real Google token was verified (stubbed verifier in the unit check). Real verification needs GOOGLE_PARTNER_CLIENT_IDS.
- Known race (not fixed): two call:start at the same instant can both pass the busy check.
- Pre-existing: unknown /api/partners paths return 401, not 404.

## Output: npm run test:e2e
```
PASS 1. partner email OTP login works
PASS 2. verification gives in_review; online gives 403 status=in_review online=403
PASS 3. approval notifies partner (1 unread verification_approved) unread=1
PASS 3. admin approves; online gives 200; fixedPayToday 500 online=200 fixedPayToday=500
PASS 4. call to offline partner gives 'Partner is offline' "Partner is offline"
PASS 3b. online with no socket -> isOnline false after grace isOnline=false
PASS 5. partner receives call:incoming
PASS 5. both sides get call:missed and CallLog is missed partnerMissed=1 userMissed=1 logged=true
PASS 6. partner gets call:ended connection_lost {"callId":"6b0d5369f94a51a3bc27ba3f","durationSeconds":2,"reason":"connection_lost"}
PASS 6. CallLog completed, durationSeconds >= 1
PASS 6. billed up to the disconnect, not the grace window durationSeconds=2
PASS 6. no double billing: second end refused "Call has already ended"
PASS 6. user's diamondBalance went down before=100 after=80
PASS 7. second call gives 'Partner is busy' "Partner is busy"
PASS 7b. missed call: chat shows 'Missed call' and is unread last=Missed call unread=4
PASS 7b. missed call creates a call_missed notification
PASS 7b. answered call: last message is a call message with status answered type=call status=answered
PASS 8. partner receives gift:received sent=201 popups=1
PASS 8. gift:received and history show bonusInr 5 for a Rose popup=5 history=5
PASS 8. history shows Rose Gift and sender name label=Rose Gift
PASS 8. dashboard giftBonusToday rises by 5 before=0 after=5
PASS 8. summary giftsCount >= 1 giftsCount=1
PASS 8. gift_received notification says +₹5 body=+₹5 from Guest explorer 5166
PASS P3. block returns blocked true status=200
PASS P3. blocked user's call gives 'Partner is not available' "Partner is not available"
PASS P3. partner chat list hides the blocked user
PASS P3. blocked user's message gives 'Message could not be delivered' "Message could not be delivered"
PASS P3. blocked user's gift gives 403 'Partner is not available' status=403
PASS P3. report created with 201 status=201
PASS P3. report appears in admin list
PASS P3. unblock returns blocked false
PASS P3. after unblock the call works ""
PASS 9. isOnline false after grace
PASS 9. online seconds today > 0 onlineSecondsToday=18
PASS 10. mark all read gives unreadCount 0 {"unreadCount":0}
PASS 10. payout in rupees: fixedPay 500, giftBonus 5, totalPayout 505 fixedPay=500 giftBonus=5 totalPayout=505
36/36 checks passed
```

## Output: npm run test:unit
```
PASS push is skipped and nothing throws when ONESIGNAL_* is unset
PASS request targets the partner by external_id, with the right headers
PASS the REST API key is never logged, even when the request fails
PASS a network error is logged and does not throw
4/4 push checks passed
PASS with GOOGLE_PARTNER_CLIENT_IDS unset, login returns 503
PASS first login creates a VIP partner with the Google email and isNewPartner true
PASS second login returns the same partner with isNewPartner false
PASS an invalid Google token gives 401
PASS an unverified Google email gives 401
5/5 google checks passed
```

## Blocked
- none

## Questions for PM
- None open. Please confirm the caller-cancel chat status (missed) versus CallLog status (declined) is what you want.
