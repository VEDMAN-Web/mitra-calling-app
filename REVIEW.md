# PM Instructions — partner-backend (v5): PHASE 2

Issued 30 Nov 2026, 14:50 IST. This replaces v4. Phase 1 stays APPROVED.

Vedant is away. Work through P1 → P6 in order, on branch `partner-backend` only. All brief rules still apply: no merge, no deploy, no secrets, no "AI-generated" comments, and **every existing User-app endpoint keeps its URL, request and response shape**. Adding fields is OK; renaming or removing them is not.

The PM checks every 12 minutes and writes verdicts here as v6, v7, and so on. Keep `pm/PROGRESS.md` "Current" updated after every numbered step. Mark each task `READY FOR REVIEW` and move on; do not wait.

New environment variables (P4, P5) are **optional**. When one is missing, the feature turns itself off quietly (log once at startup), and nothing else breaks. Add them to `.env.example` with placeholder values only.

---

## P1: Calls appear in the chat (time limit: 45 min)
**Why:** the partner's Chats screen (design screen 10) shows call rows like "Call request • 2m" and missed calls. Today real calls never show up in the conversation.
**Files:** `src/models/Message.ts`, `src/shared/services/chat.service.ts`, `src/shared/services/call.service.ts`, `src/sockets/calls.socket.ts`.
1. `Message` model: add `"missed"` to `CallMessageStatus` and the `call.status` enum. The User app already shows "missed" (checked by the PM).
2. In `chat.service.ts`, add `postSystemCallMessage(userId, partnerId, status: "answered"|"declined"|"missed", durationSeconds?)`. It uses `getOrCreateConversation`, creates a `type: "call"` message with `senderRole: "user"` and `call: { status, callerRole: "user", durationSeconds? }`, and sets `conversation.lastMessage` with the same summary text the existing `postCallLogMessage` uses (add `"Missed call"` for missed). It must **not** change `userLastReadAt` or `partnerLastReadAt`, so the partner sees it as unread. Then emit `message:new` to both rooms (`broadcastNewMessage`).
3. Call it when a real call ends:
   - ring timeout → `missed`
   - `call:respond` with `accept: false` → `declined`
   - `call:end` on a pending call → `missed`
   - `endOngoingCall` → `answered` with `durationSeconds`
   Only after the status change succeeded, so it posts once per call.
4. **Test (T9):** after a missed call, `GET /api/partners/chats` shows that conversation with `lastMessage.text === "Missed call"` and `unreadCount >= 1`. After an answered call, the last message is a `call` message with status `answered`.

## P2: Notifications (the bell on screen 9) (time limit: 60 min)
**Files:** new `src/models/Notification.ts`, new `src/shared/services/notification.service.ts`, new `src/partner/controllers/notifications.controller.ts`, new `src/partner/routes/notifications.routes.ts` (register in `src/partner/routes/index.ts`), `src/admin/controllers/partners.controller.ts`, `src/user/controllers/gift.controller.ts`, `src/sockets/calls.socket.ts`.
1. Model `Notification`: `partnerId` (indexed), `type` enum `verification_approved | verification_rejected | call_missed | gift_received`, `title`, `body`, `data` (Mixed), `readAt?: Date`, `createdAt`. Add an index on `{ partnerId: 1, createdAt: -1 }`.
2. `notifyPartner(partnerId, type, title, body, data)` creates the record, then emits socket `notification:new` with the record to the partner room (use `emitToActor`). In P4 this same function also sends the push. Write it so P4 adds one line here.
3. Create notifications when:
   - an admin approves: "You're approved! 🎉 / You can now go online and start taking calls."
   - an admin rejects: "Verification not approved" / the `rejectionReason`, or "Please check your documents and submit again."
   - a ring timeout produces a missed call: "Missed call" / "{userName} tried to call you."
   - a gift is received: "{emoji} {label} received" / "+₹{bonusInr} from {userName}".
   Notification errors must never break the main action: wrap them in try/catch and log.
4. Routes (partner auth):
   - `GET /partners/notifications?page&limit` returns `{ page, limit, unreadCount, notifications }`, newest first
   - `POST /partners/notifications/read` with body `{ ids?: string[] }`: no `ids` marks all as read. Returns `{ unreadCount }`.
   Add Swagger.
5. **Test (T9):** after admin approval, the partner has 1 unread `verification_approved`. After a gift, `gift_received` exists with "+₹5". Marking all read gives `unreadCount === 0`.

## P3: Block and report users (screen 16, "Help & safety") (time limit: 75 min)
**Files:** new `src/models/Block.ts`, new `src/models/Report.ts`, new `src/partner/controllers/safety.controller.ts`, new `src/partner/routes/safety.routes.ts` (register), new admin route and controller for reports (follow the pattern in `src/admin/`), `src/sockets/calls.socket.ts`, `src/sockets/chat.socket.ts`, `src/shared/controllers/chat.controller.ts` (`listConversations` only), `src/user/controllers/discover.controller.ts` (`sayHello` only), `src/user/controllers/gift.controller.ts`.
1. `Block`: `partnerId`, `userId`, `createdAt`; unique index `{ partnerId, userId }`.
   `Report`: `partnerId` (reporter), `userId` (reported), `reason` enum `abusive | sexual_harassment | spam | fake_profile | other`, `note?` (max 500 characters), `status` enum `open | resolved` (default `open`), `resolvedAt?`, `createdAt`.
2. Partner routes:
   - `POST /partners/blocks/:userId` (idempotent)
   - `DELETE /partners/blocks/:userId`
   - `GET /partners/blocks` returns a list with the user's `id`, `name`, `avatarUrl` (absolute, using `FILE_BASE_URL`, as elsewhere) and `blockedAt`
   - `POST /partners/reports` with `{ userId, reason, note? }` returns 201
   Validate ObjectIds and that the user exists.
3. Admin routes: `GET /admin/reports?status=open|resolved` (with partner and user names), `POST /admin/reports/:id/resolve`. Add Swagger.
4. **Enforcement.** A blocked user must not reach the partner, and must not be told that he is blocked:
   - `call:start`: error `"Partner is not available"`
   - socket `message:send` from a user to a partner who blocked him: error `"Message could not be delivered"`
   - `sayHello` and `sendGift`: return **403 "Partner is not available"**. This is a new error case only for blocked pairs; responses for everyone else stay the same.
   - the partner's `GET /partners/chats` hides conversations with users she has blocked. The user's own list is unchanged.
   - Do **not** touch the User app's fake endpoints (`POST /api/chats/message`, `/call-log`).
5. **Test (T9):** the partner blocks the user; the user's `call:start` gives "Partner is not available"; `message:send` gives "Message could not be delivered"; the partner's chat list no longer shows him. Unblock and calls work again. A report appears in admin `GET /admin/reports`.

## P4: OneSignal push (calls and alerts when the app is closed) (time limit: 60 min)
**Files:** new `src/common/utils/onesignal.ts`, `src/shared/services/notification.service.ts`, `src/sockets/calls.socket.ts`, `src/shared/services/chat.service.ts` or `src/sockets/chat.socket.ts`, `.env.example`.
1. Environment: `ONESIGNAL_APP_ID`, `ONESIGNAL_REST_API_KEY`. If either is missing, `sendPushToPartner` does nothing (log once at startup: "OneSignal not configured, push disabled").
2. `sendPushToPartner(partnerId, { title, body, data, highPriority? })`: `POST https://api.onesignal.com/notifications` using Node's built-in `fetch`, with header `Authorization: Key <REST_API_KEY>` and body `{ app_id, target_channel: "push", include_aliases: { external_id: [partnerId] }, headings: { en: title }, contents: { en: body }, data, priority: highPriority ? 10 : 5 }`. Add a 5 s timeout (AbortController). Never throw: catch, log status and message, and continue. **Never log the API key.**
   The Partner app must call `OneSignal.login(<partner _id>)` after login. Write that in a top-of-file comment so the Flutter developer sees it.
3. Send push when:
   - `call:incoming`: always, `highPriority: true`, data `{ type: "call_incoming", callId, channel, caller: { id, name } }`
   - every `notifyPartner` (P2), `highPriority: false`
   - new chat message from a user, only when the partner has no open socket (`isConnected`): title = user name, body = first 80 characters of the text, data `{ type: "message", conversationId }`
4. **Test:** a unit-style check in T9 with `ONESIGNAL_*` unset. Push is skipped and nothing errors. Also stub `fetch` once to assert the request body has `include_aliases.external_id === [partnerId]` and no secrets are logged.

## P5: "Continue with Google" login (screen 2) (time limit: 45 min)
**Files:** `package.json` (add `google-auth-library` explicitly; it is already installed through `googleapis`, so use the same major version), `src/models/Partner.ts` (`googleId?: string`, unique sparse), `src/partner/controllers/auth.controller.ts`, `src/partner/routes/auth.routes.ts`, `.env.example`.
1. Environment: `GOOGLE_PARTNER_CLIENT_IDS`, a comma-separated list of OAuth client IDs (Android, iOS, web). If missing, the route returns **503 "Google login is not configured"**.
2. `POST /partners/auth/google` with `{ idToken }`: verify it with `OAuth2Client.verifyIdToken({ idToken, audience: ids })`. Require `email_verified`. Find a partner by `googleId`, or else by `email` (then save `googleId`), or else create one with `isGuest: false, isVip: true, googleId, email, name, avatarUrl: picture`. Return the same shape as the email OTP login: `{ token, partner, isNewPartner }`. An invalid token returns 401.
3. Swagger with request and response.
4. **Test:** with the env unset, 503. With a stubbed verifier (dependency injection or `jest`-free: export a `setGoogleVerifierForTests` function), a new partner is created as VIP, and a second login returns the same partner.

## P6: Finish (time limit: 45 min)
1. `npm run test:e2e`: all old and new checks pass. Paste the output into `PROGRESS.md`.
2. `npm run build`: 0 errors.
3. Update `README.md` with: the new environment variables (names only), the list of Socket.io events the Partner app must handle (`call:incoming`, `call:missed`, `call:ended` with `reason`, `call:accepted`, `call:declined`, `gift:received`, `notification:new`, `message:new`), and the OneSignal `login(partnerId)` requirement. Keep it short.
4. Mark everything `READY FOR REVIEW`, then stop and wait for v6.

**Total time budget: about 5.5 hours.**
