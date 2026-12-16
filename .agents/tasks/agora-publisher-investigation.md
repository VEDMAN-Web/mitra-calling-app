# Agora Publisher Investigation Report

## Executive Summary

The mitra-calling-app backend is a Node.js/Express + Socket.io application with MongoDB. The existing Agora token endpoint (`POST /api/calls/agora-token`) already exists and generates a token for the **Flutter user only** — it does not create a call record or trigger any billing. No server-side Agora publisher exists. The backend has no Agora RTC Node.js SDK, no FFmpeg dependency, and no publisher UID concept. The fallback video content lives on the **Partner model** in the `videos` array (Cloudinary URLs) — there is no separate FallbackVideo model. The existing `/api/discover/{partnerId}/videos/fallback` endpoint returns the next unwatched video URL for a partner; that is the only "fallback video API" in the codebase.

**Key architectural fact that drives implementation complexity:** Agora's standard `agora-token` npm package (v2.0.7, already installed) only generates RTC tokens. There is no server-side Agora RTC publishing SDK for Node.js — Agora's server-side publishing path requires either the Agora Media Push (cloud transcoding) service, the Agora Media Gateway (which accepts RTMP/H.264 and republishes into an RTC channel), or a dedicated Linux media publisher process (Agora Linux SDK). None of these are present. The simplest viable approach given this codebase is **Agora Media Gateway** (RTMP push → Agora channel) or the **Agora Cloud Recording + Media Push** REST APIs. This is a critical decision the planning step must resolve.

---

## 1. `calls.controller.ts` — Full Content Summary

**File:** `src/user/controllers/calls.controller.ts`

Three exported functions:

### `checkCallEligibility(req, res)`
- Validates `partnerId`, confirms the partner exists, fetches the caller's `diamondBalance`.
- Calls `getRatePerMinute()` and returns `{ hasEnoughDiamonds: boolean }`.

### `getAgoraToken(req, res)`
- Validates `partnerId`, confirms the partner exists.
- Generates a **channel name** as `` `bg_${req.userId}_${Date.now()}` `` (bg = background, no relation to any CallLog).
- Derives a numeric UID from the user's MongoDB ObjectId via `uidFromId(req.userId)`.
- Calls `generateAgoraToken(channelName, uid)` using the existing Agora utility.
- Returns `{ channel, token, uid }`.
- **Does NOT create a CallLog, does NOT ring the partner, does NOT trigger billing.**
- The Swagger comment says: "background Agora connection while playing fake/fallback videos."

### `deductCallDiamonds(req, res)`
- No-op. Always returns `{ diamondsCharged: 0, diamondBalance: user.diamondBalance }`.
- Kept for backward-compatibility with older clients.

---

## 2. All User Routes (src/user/routes/)

**Route prefix:** All user routes are mounted under `/api` by `src/routes/index.ts`, then prefixed by the user router in `src/user/routes/index.ts`.

| Route | Method | Auth | Controller | Purpose |
|---|---|---|---|---|
| `/calls/history` | GET | requireUserAuth | `listCallHistory` | Paginated call history |
| `/calls/check-eligibility` | POST | requireUserAuth | `checkCallEligibility` | Diamond balance check |
| `/calls/deduct` | POST | requireUserAuth | `deductCallDiamonds` | No-op (legacy) |
| `/calls/agora-token` | POST | requireUserAuth | `getAgoraToken` | Returns `{channel, token, uid}` |
| `/discover` | GET | requireUserAuth | `listDiscoverFeed` | Partner cards |
| `/discover/:id` | GET | requireUserAuth | `getDiscoverProfile` | Single partner profile |
| `/discover/:partnerId/videos` | GET | requireUserAuth | `getPartnerVideos` | Next video or "real call" flag |
| `/discover/:partnerId/videos/fallback` | GET | requireUserAuth | `getPartnerVideoFallback` | Next video, skips real-call check |
| `/discover/:partnerId/videos/watched` | POST | requireUserAuth | `markPartnerVideoWatched` | Mark a video watched |
| `/discover/:partnerId/reels` | GET | requireUserAuth | `listReelsFeed` | Reels feed |
| `/discover/:partnerId/favorite` | POST | requireUserAuth | `toggleFavorite` | Favorite toggle |
| `/discover/:partnerId/say-hello` | POST | requireUserAuth | `sayHello` | Send greeting message |

**Call lifecycle is entirely Socket.io-based** — no REST endpoints for `call:start`, `call:respond`, `call:end`, `call:joined`.

---

## 3. Agora Utility — `src/common/utils/agora.ts`

```typescript
export function generateAgoraToken(channelName: string, uid: number): string {
  return RtcTokenBuilder.buildTokenWithUid(
    APP_ID, APP_CERTIFICATE, channelName, uid,
    RtcRole.PUBLISHER,
    TOKEN_EXPIRE_SECONDS,  // 3600
    TOKEN_EXPIRE_SECONDS
  );
}

export function uidFromId(id: string): number {
  return parseInt(id.slice(-8), 16);  // Last 8 hex chars of MongoDB ObjectId → uint32
}
```

- Uses `agora-token` npm package v2.0.7.
- `APP_ID` and `APP_CERTIFICATE` come from `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` env vars.
- All tokens use `RtcRole.PUBLISHER` — there is no `SUBSCRIBER` role used anywhere.
- Token expires in 3600 seconds (1 hour).
- **No publisher UID is defined anywhere.** No dedicated numeric constant for a bot/publisher UID exists in the codebase.
- `uidFromId` converts the last 8 hex chars of a MongoDB ObjectId to a 32-bit int. For a publisher we need a dedicated fixed numeric UID not derivable from any user/partner ID.

---

## 4. Model Schemas

### Partner Model — `src/models/Partner.ts`

| Field | Type | Notes |
|---|---|---|
| `_id` | ObjectId | MongoDB auto |
| `partnerCode` | String? | Auto-generated `PRT12345` |
| `googleId` | String? | Unique, sparse |
| `phone` | String? | Unique, sparse |
| `email` | String? | Unique, sparse, lowercase |
| `name` | String | Required |
| `age` | Number? | min 18 |
| `languages` | String[] | |
| `bio` | String? | |
| `avatarUrl` | String? | Cloudinary or /uploads/ path |
| `assets` | String[]? | Max 5 gallery images |
| `previewUrl` | String? | Cloudinary streaming URL |
| `videos` | String[]? | **Cloudinary streaming URLs — the "fallback videos"** |
| `reels` | String[]? | Cloudinary streaming URLs |
| `isOnline` | Boolean | Required; non-real partners always `true` |
| `isReal` | Boolean | `false` = admin-created fake partner |
| `isSelfRegistered` | Boolean | `true` = partner signed up via app |
| `verificationStatus` | Enum | `not_submitted\|in_review\|approved\|rejected` |
| `idDocument` | Object? | `{type, imageUrl}` |
| `selfieImageUrl` | String? | |
| `rejectionReason` | String? | |
| `onlineSince` | Date? | |
| `lastSeenAt` | Date? | |
| `createdAt` | Date | Timestamps |

**Key behaviour:** Non-real partners (`isReal: false`) have `isOnline` forced to `true` by a pre-save hook. Admin-created partners are created with `isReal: false`, `isSelfRegistered: false`, `verificationStatus: "approved"`. The `videos` array holds Cloudinary streaming URLs — these are the fallback video URLs the publisher needs to stream.

**There is NO separate FallbackVideo model.** Fallback videos = `Partner.videos[]`.

### CallLog Model — `src/models/CallLog.ts`

| Field | Type | Notes |
|---|---|---|
| `_id` | ObjectId | Used as channel name in real calls |
| `callerId` | ObjectId (ref User) | Required |
| `partnerId` | ObjectId (ref Partner) | Required |
| `type` | "video" | Required |
| `status` | Enum | `pending\|ongoing\|declined\|completed\|missed` |
| `initiatedBy` | "user"\|"partner" | Required |
| `requestedAt` | Date | Required |
| `acceptedAt` | Date? | Set when status → ongoing |
| `endedAt` | Date? | Set when call ends |
| `lastActiveAt` | Date? | Updated by heartbeat |
| `durationSeconds` | Number? | Computed at end |
| `diamondsCharged` | Number | Running total, default 0 |

**Channel naming:** In real calls the channel is `String(call._id)` (the CallLog ObjectId). In the agora-token endpoint the channel is `bg_${userId}_${Date.now()}`.

### User Model — `src/models/User.ts`

| Field | Type | Notes |
|---|---|---|
| `_id` | ObjectId | |
| `isGuest` | Boolean | |
| `phone/email` | String? | Unique, sparse |
| `name` | String | Required |
| `age/bio/avatarUrl/imageUrl` | Various | |
| `diamondBalance` | Number | Default 100 |
| `favorites` | ObjectId[] | Ref Partner |
| `createdAt` | Date | |

---

## 5. Database and ENV Vars

### DB Setup — `src/config/db.ts`
Plain `mongoose.connect(uri)`. URI from `MONGODB_URI` env var.

### `.env.example` — All ENV Vars

| Variable | Purpose |
|---|---|
| `PORT` | HTTP server port (default 5000) |
| `MONGODB_URI` | MongoDB connection string |
| `JWT_SECRET` | JWT signing secret |
| `JWT_EXPIRES_IN` | JWT expiry (default 30d) |
| `ADMIN_EMAIL / ADMIN_PASSWORD` | Seed admin credentials |
| `FILE_BASE_URL` | Prefix for local `/uploads/` paths |
| `AGORA_APP_ID` | Agora application ID |
| `AGORA_APP_CERTIFICATE` | Agora app certificate (server secret — never exposed) |
| `ONESIGNAL_APP_ID / ONESIGNAL_REST_API_KEY` | Push notifications |
| `GOOGLE_PARTNER_CLIENT_IDS` | Google OAuth client IDs |
| `PAYOUT_ENCRYPTION_KEY` | 64-char hex for payout data encryption |
| `RAZORPAY_WEBHOOK_SECRET` | Razorpay webhook HMAC secret |
| `CLOUDINARY_CLOUD_NAME / API_KEY / API_SECRET` | Cloudinary credentials |

**No Agora Media Push / Media Gateway / RTC Publisher env vars exist.** New vars will be needed for whatever publishing approach is chosen.

---

## 6. Existing Packages — `package.json`

### Runtime Dependencies
| Package | Version | Purpose |
|---|---|---|
| `agora-token` | ^2.0.7 | Agora RTC token generation only |
| `bcryptjs` | ^3.0.3 | Password hashing |
| `cloudinary` | ^2.11.0 | Media upload/delivery |
| `csv-parse` | ^7.0.3 | CSV import |
| `dotenv` | ^18.0.10 | Environment variables |
| `express` | ^5.3.0 | HTTP server |
| `google-auth-library` | ^11.3.4 | Google OAuth |
| `googleapis` | ^190.0.0 | Google APIs |
| `jsonwebtoken` | ^9.0.3 | JWT auth |
| `mongoose` | ^9.12.3 | MongoDB ODM |
| `multer` | ^2.5.0 | File upload middleware |
| `socket.io` | ^4.8.4 | WebSocket server |
| `swagger-jsdoc` / `swagger-ui-express` | Various | API docs |

### Dev Dependencies
`tsx`, `typescript`, `nodemon`, `socket.io-client`, various `@types/*`

**Critical finding: No Agora RTC Node.js SDK, no FFmpeg, no RTMP/media push library is installed.** The `agora-token` package only generates JWT tokens — it does not publish video streams.

---

## 7. Billing and Diamond Deduction Logic

### Location
- `src/shared/services/call.service.ts` — billing timers, `registerCallJoin`, `billCallChunk`, `endOngoingCall`
- `src/shared/services/callRate.service.ts` — `getRatePerMinute()` from CallRate collection
- `src/config/diamondPackages.ts` — fallback constant `DIAMONDS_PER_MINUTE_CALL = 20`

### How Billing Works (Critical — Must Be Preserved)
1. **Socket.io driven:** `call:start` → creates CallLog `status: "pending"`. `call:respond(accept:true)` → sets `status: "ongoing"`.
2. **Both sides must send `call:joined`** (after their Agora SDK confirms RTC channel join). `registerCallJoin(io, callId, side, intervalSeconds)` is called per side.
3. **Billing starts only when BOTH user and partner have sent `call:joined`** — this triggers `billCallChunk` immediately (prepaid), then sets an `setInterval` repeating every `chunkSeconds`.
4. Each chunk: deducts diamonds from `User.diamondBalance`, creates a `Transaction`, increments `CallLog.diamondsCharged`, creates a `PartnerTransaction` for the partner's earnings.
5. If the user can't afford the next chunk → `endOngoingCall(io, callId, "out_of_diamonds")`.
6. `call:end` socket event → `endOngoingCall(io, callId, "hangup")` — clears billing timer, marks CallLog `completed`.
7. **For the publisher flow:** billing must still work. The publisher needs to send `call:joined` on behalf of the "partner" side, so billing starts when both the Flutter user and the publisher have joined.

### Key Constants
- `RING_TIMEOUT_MS`: 30 seconds
- `CALL_RECONNECT_GRACE_MS`: 20 seconds
- `PRESENCE_GRACE_MS`: 60 minutes
- Billing chunk: 30 or 60 seconds (client-chosen via `call:joined` payload)

---

## 8. Call Lifecycle — Socket.io Events

All call events are in `src/sockets/calls.socket.ts`:

| Event (direction) | Payload | Effect |
|---|---|---|
| `call:start` (client→server, user) | `{partnerId}` | Creates CallLog pending, rings partner, returns `{call, channel, token}` |
| `call:start` (client→server, partner) | `{userId}` | Creates CallLog pending, rings user, returns `{call, channel, token}` |
| `call:incoming` (server→partner) | `{callId, channel, caller}` | Partner receives ring |
| `call:respond` (client→server) | `{callId, accept}` | Accept→ongoing+token; decline→declined |
| `call:accepted` (server→caller) | `{callId, channel}` | Caller told call accepted |
| `call:joined` (client→server) | `{callId, intervalSeconds?}` | Registers RTC join; billing starts when both sides joined |
| `call:end` (client→server) | `{callId}` | Ends call; triggers `endOngoingCall` |
| `call:ended` (server→both) | `{callId, durationSeconds, reason}` | Both sides notified of end |
| `call:missed` (server→both) | `{callId}` | Ring timeout expired |
| `call:diamonds_deducted` (server→user) | `{callId, diamondsCharged, diamondBalance}` | Billing event per chunk |
| `call:earning_credited` (server→partner) | `{callId, amountDiamonds, amountInr}` | Partner billing event |

**Channel name for real calls:** `String(call._id)` (the CallLog's MongoDB ObjectId).

---

## 9. Fallback Video API

**Endpoint:** `GET /api/discover/:partnerId/videos/fallback`  
**Handler:** `getPartnerVideoFallback` in `src/user/controllers/discover.controller.ts`  
**Returns:** `{ _id: partnerId, video: { url, index } | null }`

The `video.url` is a Cloudinary streaming URL from `Partner.videos[]`. The PartnerVideoView model tracks which URLs a user has watched (`watchedUrls: string[]`). `nextUnwatchedVideo` finds the first unwatched URL.

**There is no separate `/api/calls/fallback-video` endpoint.** The fallback video URL lives in `Partner.videos[0..n]` — Cloudinary HLS/MP4 streaming URLs.

---

## 10. Existing Call-Start/End Logic for Non-Real Partners

Currently, non-real (fake) partners:
- Always appear online (`isOnline` forced to `true` by pre-save hook).
- **Are callable via the same `call:start` socket event** as real partners.
- The `assertPartnerCallable` check only tests `verificationStatus === "approved"` and blocks/busy status — it does NOT check `isReal`.
- After `call:start`, the backend emits `call:incoming` to the partner's socket room. For fake partners who have no actual socket connection, this event goes to an empty room (nobody receives it, no partner socket is connected).
- The ring timer fires after `RING_TIMEOUT_MS` (30s) and marks the call `missed`.
- **No automatic call acceptance mechanism for fake partners exists yet.** The Flutter app apparently uses the agora-token endpoint (background connection) rather than the real call flow for fake partners.

**The agora-token endpoint (`POST /api/calls/agora-token`) is the current workaround:** Flutter connects to Agora in the background using this token, plays the fallback video locally, and doesn't go through the real call flow. This means **no billing, no call history** for fake partner interactions currently.

---

## 11. Full `src/` Directory Tree

```
src/
├── server.ts
├── routes/index.ts
├── admin/
│   ├── controllers/
│   │   ├── auth.controller.ts
│   │   ├── callRates.controller.ts
│   │   ├── calls.controller.ts
│   │   ├── chats.controller.ts
│   │   ├── diamondPackages.controller.ts
│   │   ├── partners.controller.ts
│   │   ├── payoutAccounts.controller.ts
│   │   ├── reports.controller.ts
│   │   ├── users.controller.ts
│   │   └── withdrawals.controller.ts
│   ├── routes/ (callRates, calls, chats, diamondPackages, index, partners, payoutAccounts, reports, users, withdrawals)
│   └── swagger/admin.swagger.ts
├── common/
│   ├── middleware/ (auth.ts, errorHandler.ts)
│   ├── types/express.d.ts
│   └── utils/ (agora.ts, asyncHandler.ts, brevo.ts, cloudinary.ts, encryption.ts, giftBonus.ts, googleAuth.ts, HttpError.ts, istDay.ts, jwt.ts, onesignal.ts, password.ts, razorpay.ts)
├── config/ (db.ts, diamondPackages.ts, gifts.ts, presence.ts, upload.ts, wallet.ts)
├── models/ (Admin, AdminActivityLog, Attendance, BlacklistedToken, Block, CallLog, CallRate, Conversation, DiamondPackage, Message, Notification, Otp, Partner, PartnerTransaction, PartnerVideoView, PaymentOrder, PayoutAccount, Report, Transaction, User, WithdrawalRequest)
├── partner/
│   ├── controllers/ (attendance, auth, earnings, googleAuth, notifications, profile, safety, users, wallet)
│   └── routes/ (attendance, auth, calls, chat, earnings, index, notifications, profile, safety, users, wallet)
├── scripts/ (various seed scripts)
├── shared/
│   ├── controllers/ (calls.controller.ts, chat.controller.ts)
│   └── services/ (adminSeed, block, call, callRate, chat, heartbeat, notification, otp, payoutAccount, presence, tokenBlacklist, wallet)
├── sockets/ (calls.socket.ts, chat.socket.ts, connections.ts, rooms.ts)
├── swagger/ (components.ts, filterByTag.ts)
├── user/
│   ├── controllers/ (auth, calls, diamonds, discover, gift, profile, razorpay, safety)
│   └── routes/ (auth, calls, chat, diamonds, discover, gift, index, profile, safety)
└── webhooks/ (controllers/razorpay, routes/webhooks)
```

---

## 12. What Already Exists vs. What Needs Building

### Already exists
- `POST /api/calls/agora-token` — returns `{channel, token, uid}` for Flutter user. No billing.
- `GET /api/discover/:partnerId/videos/fallback` — returns next unwatched Cloudinary video URL.
- `generateAgoraToken(channelName, uid)` utility — generates RTC tokens.
- `uidFromId(id)` — derives numeric UID from MongoDB ObjectId.
- `call.service.ts` — full billing engine: `registerCallJoin`, `billCallChunk`, `endOngoingCall`.
- `calls.socket.ts` — full call lifecycle: `call:start`, `call:respond`, `call:joined`, `call:end`.
- Partner model with `videos[]` as fallback content and `isReal: false` for fake partners.
- Billing, call history, diamond deduction — all complete and working.

### Does NOT exist (must be built)
- Any server-side Agora RTC publisher/bot that joins a channel and streams video.
- Automatic call acceptance for fake/non-real partners.
- A publisher UID constant or env var.
- A publisher Agora token generator.
- Any session manager that tracks active publisher instances.
- Any RTMP/media pipeline integration.
- Any mechanism to call `registerCallJoin(io, callId, "partner")` on behalf of a fake partner.

---

## 13. Critical Technical Constraint: How to Actually Publish Video into Agora

The requirement says: "Use a supported Agora-compatible server-side or dedicated publisher SDK."

**Available server-side options (from Agora's documentation):**

1. **Agora Media Push (REST API):** Pushes a CDN stream from an Agora channel to external RTMP. This is the **wrong direction** — it exports from Agora, not into it.

2. **Agora Media Gateway (RTMP injection into Agora):** Accepts an RTMP stream and publishes it into an Agora RTC channel. This requires: (a) a separate process that generates an RTMP stream from the MP4 file (e.g. FFmpeg), and (b) the Media Gateway REST API to register the stream. This is the right direction and the most practical approach.

3. **Agora Linux C++ SDK / Agora Server SDK:** A native SDK that runs on Linux and can join an Agora channel and push raw video frames. No Node.js bindings. Requires a separate process.

4. **Agora Cloud Player / RTMP Inject:** `addInjectStreamUrl` (deprecated) / newer "Media Inject" — injects an HTTP video URL as a stream. This is the simplest path but is deprecated.

**Recommended approach for this codebase:**
Use the **Agora Media Gateway** (or the successor "Media Push REST API for injection"). This requires:
- FFmpeg to read the Cloudinary MP4/HLS URL and output RTMP
- A Node.js child process or separate worker managing FFmpeg
- Agora Media Gateway REST calls to register/start/stop the inject
- New env vars: `AGORA_CUSTOMER_KEY`, `AGORA_CUSTOMER_SECRET` (for REST API auth)

**Alternative (simpler but deprecated):** `addInjectStreamUrl` via Agora's legacy stream injection — uses a plain HTTP video URL. If Agora still supports this for the app's SDK version, it eliminates the FFmpeg requirement and can be initiated via a REST call.

---

## 14. Recommendations for Implementation

### Architecture Decision
The publisher must work as follows:

1. When a user starts a call with a **non-real partner** (`partner.isReal === false`):
   - Auto-accept the call on behalf of the fake partner (server-side, bypass the ring/respond flow).
   - Or: add logic so the fake partner auto-responds in `call:start`.
   - Create the CallLog as `ongoing` immediately.
   - Generate a publisher token for the fixed publisher UID.
   - Call `registerCallJoin(io, callId, "partner")` on behalf of the fake partner (so billing starts when the Flutter user also joins).

2. The Flutter user:
   - Gets `{call, channel, token}` from `call:start` as usual.
   - Joins the Agora channel with their token.
   - Sends `call:joined` — at that point billing starts.

3. The publisher service:
   - Receives the `{channel, publisherToken, videoUrl}`.
   - Initiates video streaming into the Agora channel using Agora Media Gateway + FFmpeg (or stream injection).
   - Monitors for `call:ended` or video completion → stops the stream.

4. Billing, call history, diamond deduction work exactly as today because the CallLog and `call.service.ts` are unchanged.

### Files to Create
- `src/shared/services/agoraPublisher.service.ts` — publisher session manager
- `src/shared/services/fakePartnerCall.service.ts` — auto-accept + publisher launch for fake partners
- Extend `src/sockets/calls.socket.ts` — `call:start` branch for non-real partners
- Extend `src/common/utils/agora.ts` — `generatePublisherToken(channel)` using a fixed publisher UID
- New ENV vars: `AGORA_PUBLISHER_UID`, `AGORA_CUSTOMER_KEY`, `AGORA_CUSTOMER_SECRET`

### Files NOT to Touch
- `src/models/*` — no schema changes needed
- `src/shared/services/call.service.ts` — billing logic stays identical
- `src/user/controllers/calls.controller.ts` — agora-token endpoint stays identical
- `src/user/controllers/discover.controller.ts` — fallback video API stays identical
- Existing authentication, routes, middleware

### Publisher UID
Agora UIDs are 32-bit unsigned integers. The existing `uidFromId` converts a MongoDB ObjectId's last 8 hex chars to uint32. A safe fixed publisher UID should be a value that can never collide with any real user UID. Recommendation: `AGORA_PUBLISHER_UID` env var, default to `1` or a constant like `999999999` with documentation.

### Duplicate Session Guard
The publisher session manager must use an in-memory Map keyed by `callId` (like the existing `billingTimers` map) to prevent duplicate publishers per call. On server restart, `endAllOngoingCallsOnStartup` already ends all ongoing calls, so publisher sessions are inherently cleaned up.

---

## 15. Progress / State of Implementation

From `pm/PROGRESS.md`: All Phase 1 (T0–T9) and Phase 2 (P1–P6) tasks are complete and approved. The codebase is at a clean, tested state (36/36 e2e checks, 9/9 unit checks, build clean). The Agora publisher feature is entirely new work — nothing has been started.

**Tests available:**
- `npm run test:e2e` — `tests/e2e-partner.ts` (36 checks)
- `npm run test:unit` — `tests/push.unit.ts`, `tests/google.unit.ts`, `tests/razorpay.unit.ts` (9 checks)
- `npm run build` — TypeScript compile

---

## Conclusions

1. **No fallback video publisher exists.** The current `agora-token` endpoint gives Flutter a token for a background Agora channel — Flutter plays the video locally, NOT through Agora RTC. Billing and call history do not apply to this flow.

2. **Fallback video URLs are `Partner.videos[]`** — Cloudinary streaming URLs. No separate model. Retrieved via `GET /api/discover/:partnerId/videos/fallback`.

3. **Billing is clean and self-contained** in `call.service.ts`. It only requires both sides to send `call:joined`. The publisher just needs to call `registerCallJoin(io, callId, "partner")` server-side.

4. **The hard part is Agora video publishing from Node.js.** No suitable npm package exists for direct RTC publishing. The Agora Media Gateway (RTMP injection) + FFmpeg subprocess is the recommended approach. This requires new env vars and potentially a separate process.

5. **No schema changes needed.** `Partner.isReal` already distinguishes fake from real partners. `CallLog` already supports the full billing lifecycle. The `videos[]` field already holds fallback content.

6. **The existing call flow is reusable.** Auto-accepting calls for fake partners requires a ~15-line change to `calls.socket.ts` (detect `!partner.isReal` in the `call:start` handler and skip the ring/respond flow). The billing machinery kicks in automatically once `registerCallJoin` is called for both sides.
