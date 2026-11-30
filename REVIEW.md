# PM Review — partner-backend (v3)

Last reviewed commit: `fa77492` (30 Nov 2026, 14:32 IST). This version replaces any earlier REVIEW.md.

Strong work: T6–T9 are solid, and you found and fixed the `call:end` on missed calls bug yourself. Your progress log is now current; keep it that way.

## Verdicts
| Task | Verdict |
|---|---|
| T0, T1 | APPROVED |
| T2 | CHANGES NEEDED: item 1 |
| T3 | **UNBLOCKED, do it now.** Vedant decided that partners who sign up in the Partner app are real hosts and go in the VIP tab. Add `isVip: true` to the 3 `Partner.create(...)` calls in `src/partner/controllers/auth.controller.ts`. Nothing else. 10 min. |
| T4 | CHANGES NEEDED: items 2, 4 |
| T5 | APPROVED (the missed-call bug is fixed in T6). Small change in item 5. |
| T6 | CHANGES NEEDED: item 4 (answers your questions 1 and 2) |
| T7 | CHANGES NEEDED: **amendment below** (gift money in rupees) |
| T8 | APPROVED |
| T9 | APPROVED. Add the new checks listed in each item. |

## Answers to your questions
1. **Bill up to the disconnect time, not the grace window:** yes, see item 4.
2. **Server restart billing:** bill only up to the last heartbeat, see item 4.
3. **Presence after a crash:** use `lastSeenAt`, see item 4.
4. **401 vs 404 under /api/partners:** leave it, out of scope.
5. **pm-board:** not available yet. Vedant pastes reviews into your chat.
6. **mongodb-memory-server not in package.json:** accepted.

## Changes needed (do them in this order)

**Item 1 (T2): leftover upload files.** In `submitVerification`, before throwing the `404` and the `409`, delete both uploaded files:
`await Promise.all([idImage, selfieImage].map(f => fs.promises.unlink(f.path).catch(() => {})));`

**Item 2 (T4): online forever if she never connects a socket.** At the end of `goOnline`, add `if (!isConnected("partner", partnerId)) scheduleOffline(partnerId, now);`
T9 check: with `PRESENCE_GRACE_MS` short, go online over REST with no socket; after the grace, `isOnline` is false.

**Item 3: T3** (see the table).

**Item 4 (T4 + T6): heartbeat, so restarts and drops are billed and counted fairly.**
1. `src/sockets/connections.ts`: add `connectedIds(role): string[]`.
2. New `src/shared/services/heartbeat.service.ts` with `startHeartbeat()`. Every 60 s it:
   (a) runs `CallLog.updateMany({ status: "ongoing" }, { $set: { lastActiveAt: now } })`
   (b) sets `lastSeenAt: now` on partners whose ids are in `connectedIds("partner")`, with one `updateMany`.
   Wrap each in try/catch and log. Call `startHeartbeat()` in `server.ts` after the startup sweeps. Single-process comment as before.
3. `CallLog` model: add optional `lastActiveAt: Date`.
4. `endOngoingCall(io, callId, reason, endedAt = new Date())`: use the passed `endedAt`, but never earlier than `acceptedAt` (duration stays at least 1 s).
   - **connection_lost:** record `lostAt = new Date()` when the actor's last socket closes, and pass `lostAt` to `endOngoingCall` when the grace timer fires.
   - **server_restart:** pass `call.lastActiveAt ?? call.acceptedAt`.
5. `sweepOnStartup` (presence): use `disconnectedAt = partner.lastSeenAt ?? now`. Select `lastSeenAt` as well.
6. T9 checks:
   - the connection_lost call bills `durationSeconds` up to the disconnect moment, not including the grace window (assert `durationSeconds < CALL_RECONNECT_GRACE_MS/1000 + 2` when the user drops right after accept)
   - no double billing still holds.

**Item 5 (T5): stuck ringing calls after restart.** In `markStaleRingingCallsMissed`, mark **all** `pending` calls as `missed`, not only those older than `RING_TIMEOUT_MS`. No ring timer survives a restart, so a newer pending call would otherwise stay pending forever and block the partner as "busy".

**Item 6 (T7): amendment, gift money in rupees.** Vedant's decision overrides the brief.
- **Rule:** the partner earns `PARTNER_INR_PER_GIFT_DIAMOND` rupees for every diamond a user spends on a gift. Set it to `0.05` in `src/config/gifts.ts`. This is a **placeholder**: Vedant will set the final number later, so it must exist in exactly one place. Never hard-code `0.05` or `0.1` anywhere else.
- Keep `PARTNER_GIFT_SHARE`, `amountDiamonds` and the `sendGift` **HTTP response** exactly as they are; the user side depends on them.
- `PartnerTransaction` model: add optional `amountInr: Number`. In `sendGift`, save `amountInr: gift.diamonds * PARTNER_INR_PER_GIFT_DIAMOND`.
- One helper, `bonusInrOf(tx)`, returns `tx.amountInr ?? tx.amountDiamonds * 2 * PARTNER_INR_PER_GIFT_DIAMOND` (for old records). In aggregations use `{ $ifNull: ["$amountInr", { $multiply: ["$amountDiamonds", 2 * PARTNER_INR_PER_GIFT_DIAMOND] }] }`.
- **All partner-facing money is in rupees:**
  - `getDashboard`: `giftBonusToday` in ₹. Add `totalPayoutToday = fixedPayToday + giftBonusToday`.
  - `getPayoutSummary`: `giftBonus` and `totalPayout` in ₹. It currently adds ₹500 to a diamond count, which is wrong.
  - `gift:received` payload: replace `partnerBonus` with `bonusInr`.
  - Gift history items: replace `bonus` with `bonusInr`.
  - `/gifts/summary` returns `{ date, giftsCount, giftDiamondsTotal, bonusTotalInr }`. **Remove `sharePercent`**; the "50% share" wording is being dropped from the app.
- Update Swagger for every changed response.
- T9 checks: a Rose gives `bonusInr === 5` in `gift:received` and in history; dashboard `giftBonusToday` rises by 5; payout `totalPayout === 500 + gift ₹`.

## Done when
All items are fixed, T3 is done, `npm run test:e2e` passes with the new checks, and every task in `PROGRESS.md` is marked `READY FOR REVIEW` with self-audit notes. Time limit for this round: **90 min**.
