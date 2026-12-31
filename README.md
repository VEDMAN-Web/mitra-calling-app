# Mitra Calling App — Backend

Node.js + Express + TypeScript + MongoDB backend for the Mitra app. It serves two client apps against one backend:

- **User app** — customers who browse, chat with, send gifts to, and call Partners (diamond wallet).
- **Partner app** — the people who get called. They verify their identity, go online/offline, chat, accept/decline calls, and earn fixed daily pay + gift bonus into a wallet they can withdraw from.

## Tech stack

- Node.js, Express 5, TypeScript
- MongoDB with Mongoose
- JWT auth (role-scoped: `user` / `partner`)
- Socket.io for real-time chat and call signaling
- Multer for partner ID/selfie uploads (served from `/uploads`)
- Swagger (OpenAPI) docs via `swagger-jsdoc` + `swagger-ui-express`

## Setup

```bash
npm install
cp .env.example .env   # adjust values if needed
npm run dev
```

Requires a running MongoDB instance (default: `mongodb://localhost:27017/mitra_calling_app`).

## Environment variables (`.env`)

| Variable          | Description                                         | Default                                      |
|-------------------|------------------------------------------------------|-----------------------------------------------|
| `PORT`            | HTTP port                                             | `5000`                                        |
| `MONGODB_URI`      | MongoDB connection string                             | `mongodb://localhost:27017/mitra_calling_app` |
| `JWT_SECRET`       | Secret used to sign JWTs                              | —                                              |
| `JWT_EXPIRES_IN`    | JWT expiry                                            | `30d`                                         |
| `ADMIN_EMAIL`       | Seeds the first `Admin` account on startup (if none exists yet) | —                              |
| `ADMIN_PASSWORD`    | Password for that seeded admin account                | —                                              |
| `PAYOUT_ENCRYPTION_KEY` | 64-char hex (32 bytes), encrypts partner bank account number + PAN at rest | — |

## Scripts

| Command              | Description                                   |
|----------------------|------------------------------------------------|
| `npm run dev`         | Start the server in watch mode (tsx)           |
| `npm run start:dev`   | Same as `dev`                                  |
| `npm run build`       | Compile TypeScript to `dist/`                  |
| `npm start`           | Run the compiled server (`dist/server.js`)      |

## API docs

Once the server is running, there are three separate interactive Swagger pages — one per app:

```
http://localhost:5000/user/api-docs     # auth, discover, chats, diamonds, calls
http://localhost:5000/partner/api-docs  # partner auth/profile/verification/availability/chats/calls/earnings
http://localhost:5000/admin/api-docs    # admin auth + partner/user/withdrawal/payout/diamond-package/call-rate/report management
```

Get a JWT via `POST /api/auth/guest` (user), `POST /api/partners/auth/otp/verify` (partner), or `POST /api/auth/admin/login` (admin), then click **Authorize** on the matching Swagger page and paste the token to try protected endpoints.

## API overview

All routes are prefixed with `/api`.

**User-facing**
- **Auth** — `POST /auth/guest`, `POST /auth/otp/request`, `POST /auth/otp/verify`
- **Users** — `GET/PATCH /users/me`, `GET /users/:id`
- **Discover** — `GET /discover` (approved partners), `POST /discover/:partnerId/favorite`, `POST /discover/:partnerId/say-hello`, `POST /discover/:partnerId/gift`
- **Chats** — `GET /chats`, `GET/POST /chats/:conversationId/messages` (also pushed in real time over Socket.io)
- **Diamonds** — `GET /diamonds/balance`, `GET /diamonds/packages`, `POST /diamonds/purchase`, `GET /diamonds/transactions`
- **App links** — `GET /app-links` (public; Terms / Privacy / Help URLs of the user app)
- **Calls** — `POST /calls/check-eligibility`, `POST /calls/agora-token`, `POST /calls/agora-publisher/stop`, `GET /calls/history` (real-time call signaling via Socket.io `call:start`, `call:respond`, `call:joined`, `call:end`)

**Partner-facing** (`/api/partners/*`)
- **Auth** — `POST /partners/auth/otp/request`, `POST /partners/auth/otp/verify`
- **Profile** — `GET/PATCH /partners/me`, `POST /partners/verification` (multipart: `idType`, `idImage`, `selfieImage`), `POST /partners/availability`
- **Earnings** — `GET /partners/dashboard` (today's numbers), `GET /partners/payout?date=YYYY-MM-DD`, `GET /partners/gifts`
- **Wallet & withdrawals** — `GET /partners/wallet`, `GET /partners/wallet/transactions`, `GET/PUT /partners/payout-account`, `POST/GET /partners/withdrawals`
- **Chats** — `GET /partners/chats`, `GET/POST /partners/chats/:conversationId/messages` (same conversations as the user side, mirrored for the partner's auth)
- **App links** — `GET /partners/app-links` (public; Terms / Privacy / Help URLs of the partner app)
- **Calls** — `POST /partners/calls/:callId/respond` (accept/decline), `POST /partners/calls/:callId/end`, `GET /partners/calls/history`

**Admin** (`/api/admin/*`, admin JWT via `POST /auth/admin/login`)
- **Auth** — `POST /auth/admin/login`, `POST /auth/admin/change-password`, `POST /auth/admin/forgot-password/request|verify-otp|reset`
- `GET /admin/partners/pending`, `POST /admin/partners/:id/approve`, `POST /admin/partners/:id/reject`
- **Withdrawals** — `GET /admin/withdrawals?status=`, `POST /admin/withdrawals/:id/mark-paid`, `POST /admin/withdrawals/:id/reject`
- **Payout accounts** — `GET /admin/partners/:id/payout-account`, `POST /admin/partners/:id/payout-account/reveal|approve|reject`, `POST /admin/partners/:id/adjustment`
- **App links** — `GET/PUT /admin/app-links` (Terms / Privacy / Help URLs of the user and partner app)

## New endpoints — request & response reference

Added on the `partner-withdrawals` branch. Money fields are in **paise** (₹1 = 100 paise) unless stated otherwise. All endpoints below need a bearer JWT (partner or admin, as noted) — admin auth moved from the old `x-admin-key` header to a JWT issued by `POST /auth/admin/login`.

### Partner wallet & payout account

#### `GET /partners/wallet`
Wallet summary. `canWithdraw` is `false` when payout details are missing or rejected, a request is already waiting, or the balance is below the minimum (₹500) — `whyNot` says which.
```json
{ "availablePaise": 125000, "pendingPaise": 0, "earnedTodayPaise": 5000, "canWithdraw": true, "whyNot": null }
```

#### `GET /partners/wallet/transactions?page=1&limit=20`
Ledger history, newest first.
```json
{
  "page": 1, "limit": 20,
  "transactions": [
    { "id": "...", "type": "gift_bonus", "amountPaise": 2500, "label": "Rose from Riya", "createdAt": "2026-01-01T10:00:00Z" },
    { "id": "...", "type": "withdrawal", "amountPaise": -50000, "label": "Withdrawal", "createdAt": "2026-01-01T09:00:00Z" }
  ]
}
```
`type` is one of `gift_bonus`, `fixed_pay`, `call_pay`, `withdrawal`, `withdrawal_reversal`, `adjustment`.

#### `GET /partners/payout-account`
My saved payout details (masked), or `account: null` if never saved.
```json
{ "account": { "method": "upi", "maskedTo": "UPI ••••@okaxis", "accountHolder": null, "ifsc": null, "hasPan": false, "status": "approved", "rejectReason": null } }
```

#### `PUT /partners/payout-account`
Saved details can be used at once (`status: "approved"`); admin checks them on each withdrawal request. `method: "upi"` requires `upiId`; `method: "bank"` requires `accountHolder`, `accountNumber`, `ifsc`. `pan` is optional either way.
```json
// Request
{ "method": "bank", "accountHolder": "Riya Sharma", "accountNumber": "123456789012", "ifsc": "HDFC0001234", "pan": "ABCDE1234F" }
```
```json
// Response 200 (same shape as GET)
{ "account": { "method": "bank", "maskedTo": "Bank ••••9012", "accountHolder": "Riya Sharma", "ifsc": "HDFC0001234", "hasPan": true, "status": "approved", "rejectReason": null } }
```
`400` if a required field for the chosen method is missing.

#### `POST /partners/withdrawals`
Ask to withdraw money. Fails (`400`) if payout details are missing or rejected, the amount is below ₹500 or above the available balance; `409` if a request is already waiting.
```json
// Request
{ "amountPaise": 50000 }
```
```json
// Response 201
{ "id": "...", "amountPaise": 50000, "status": "requested", "payTo": { "method": "bank", "maskedTo": "Bank ••••9012" }, "requestedAt": "2026-01-01T10:00:00Z" }
```

#### `GET /partners/withdrawals?page=1&limit=20`
My past withdrawal requests.
```json
{
  "page": 1, "limit": 20,
  "requests": [
    { "id": "...", "amountPaise": 50000, "status": "paid", "payTo": { "method": "bank", "maskedTo": "Bank ••••9012" }, "utr": "UTR123456", "rejectReason": null, "requestedAt": "...", "processedAt": "..." }
  ]
}
```
`status` is one of `requested`, `processing`, `paid`, `rejected`. `payoutMode` is `manual` or `razorpayx`.

### Admin — payout mode toggle & RazorpayX
- `GET /admin/payout-settings` — returns `{ payoutSettings: { autoPayoutEnabled, razorpayXConfigured, updatedAt } }`
- `PUT /admin/payout-settings` — `{ autoPayoutEnabled: true | false }`; the setting is stored but not used: every request waits for an admin. RazorpayX payouts are finalized via `/api/webhooks/razorpay` (`payout.processed` / `payout.failed` / `payout.reversed`).
- `POST /admin/withdrawals/{id}/reveal` — full UPI / bank details saved with the request (the ones to pay).
- `POST /admin/withdrawals/{id}/pay-razorpay` — manually trigger RazorpayX payout for a waiting `requested` withdrawal.

### App links — Terms & Conditions / Privacy Policy / Help & Support
Both apps open these three pages; admin can change the URLs, so the apps must fetch them instead of hardcoding.
- `GET /app-links` — **user app**, public (no token), so it also works before login. Returns `{ links: { termsUrl, privacyUrl, helpUrl } }` with only the user app's links.
- `GET /partners/app-links` — **partner app**, public (no token). Same shape, only the partner app's links.
- Both always return all 3 links (built-in defaults until admin changes one).
- `GET /admin/app-links` — admin; both apps' links: `{ links: { user: {...}, partner: {...} }, updatedAt }`.
- `PUT /admin/app-links` — admin; send only what changes, e.g. `{ "partner": { "termsUrl": "https://..." } }`. Every link must be `https://`. Unknown keys or an empty body → `400`. Changes are written to the admin activity log (`app_links_update`).

### Partner auth

#### `POST /partners/auth/logout`
Ends the partner's online session if she's currently online (same effect as going offline), then the client discards its JWT. Requires partner JWT.
```json
{ "message": "Logged out" }
```
> `POST /partners/auth/guest` (instant guest login) was **removed** on this branch — partners must log in with phone or email OTP, or Google.

### Admin — withdrawals

#### `GET /admin/withdrawals?status=requested`
List withdrawal requests across all partners. Omit `status` to get every request.
```json
{
  "requests": [
    {
      "id": "...", "partner": { "id": "...", "name": "Riya Sharma", "partnerCode": "P1023" },
      "amountPaise": 50000, "payTo": { "method": "bank", "maskedTo": "Bank ••••9012" },
      "status": "requested", "utr": null, "rejectReason": null,
      "requestedAt": "...", "processedAt": null
    }
  ]
}
```

#### `POST /admin/withdrawals/{id}/mark-paid`
Mark a request paid after sending the money manually; requires the bank reference number (UTR) as proof, notifies the partner.
```json
// Request
{ "utr": "UTR123456" }
```
```json
// Response 200
{ "id": "...", "status": "paid", "utr": "UTR123456" }
```
`400` if `utr` missing, `404` if not found, `409` if already processed.

#### `POST /admin/withdrawals/{id}/reject`
Rejects the request, writes the money back to her wallet (`withdrawal_reversal` ledger line), notifies the partner.
```json
// Request
{ "reason": "Wrong bank details" }
```
```json
// Response 200
{ "id": "...", "status": "rejected", "rejectReason": "Wrong bank details" }
```
`400` if `reason` missing, `404` if not found, `409` if already processed.

### Admin — payout accounts

#### `GET /admin/partners/{id}/payout-account`
Same masked shape as the partner's own `GET /partners/payout-account`, or `account: null`.

#### `POST /admin/partners/{id}/payout-account/reveal`
Shows the full, decrypted account number and PAN. Logged to the activity log.
```json
{ "method": "bank", "upiId": null, "accountHolder": "Riya Sharma", "accountNumber": "123456789012", "ifsc": "HDFC0001234", "pan": "ABCDE1234F" }
```

#### `POST /admin/partners/{id}/payout-account/approve`
Optional: a withdrawal does not need this. No request body. Returns the masked account (same shape as GET), `status: "approved"`. `404` if she never saved one.

#### `POST /admin/partners/{id}/payout-account/reject`
```json
// Request
{ "reason": "Name does not match ID" }
```
Returns the masked account with `status: "rejected"` and `rejectReason` set. `400` if `reason` missing, `404` if never saved.

#### `POST /admin/partners/{id}/adjustment`
Correct a mistake in a partner's wallet balance by hand; writes a signed `adjustment` ledger line, never edits/deletes existing lines.
```json
// Request
{ "amountPaise": -2000, "reason": "Reversing a duplicate gift credit" }
```
```json
// Response 201
{ "success": true }
```
`400` if `amountPaise` is zero/not a whole number, or `reason` missing.

### Changed responses on existing endpoints (not new routes, but worth knowing)

- **Agora Cloud Player video calls (replaces `GET /discover/{partnerId}/videos` and `GET /discover/{partnerId}/videos/fallback`)** — Both endpoints were removed. Non-real partners (`isReal: false`) are called directly via Socket.io `call:start` (or `POST /calls/agora-token` for fallback when a real partner is offline, busy, missed, or declined). The backend streams the partner's next unwatched video via Agora Cloud Player (`publisherUid`), automatically marks it as watched in `PartnerVideoView`, creates a `CallLog`, and bills diamonds once the app emits `call:joined`. `POST /discover/{partnerId}/videos/watched` remains only for `GET /discover/reels`.
- **`GET /partners/payout`** — now also returns `availablePaise` and `pendingPaise` (current wallet balance) alongside the existing daily `fixedPay` / `giftBonus` / `totalPayout` figures.

## How the pieces fit together

- A **User** calls/chats/gifts a **Partner** — they're different Mongo collections with separate JWTs (`role: "user"` vs `role: "partner"` in the token), so a user's token can't hit partner-only routes and vice versa.
- A **Partner** only shows up in Discover once `verificationStatus` is `approved` (submit via `/partners/verification`, approve via the admin endpoints — there's no admin UI yet, just these endpoints).
- Going online (`POST /partners/availability`) the first time in a calendar day creates an `Attendance` row. The ₹500 fixed daily pay (`PARTNER_FIXED_DAILY_PAY` in `src/config/gifts.ts`) is only credited once she's been online at least `MIN_ONLINE_SECONDS_FOR_FIXED_PAY` (`src/config/wallet.ts`, 4 hours by default) that day — checked on disconnect and every heartbeat tick (`src/shared/services/wallet.service.ts` `awardFixedPayIfEligible`).
- **Calls** go through a request lifecycle: `pending` (ringing, pushed via `call:incoming`) → partner `respond`s → `ongoing` or `declined` → `completed` on end. Diamonds are billed automatically by the backend, prepaid in chunks (30s or 60s, chosen by the app via `call:joined`'s `intervalSeconds`): the first chunk is charged the instant both sides emit `call:joined` after their Agora join succeeds, then another chunk upfront every `intervalSeconds` after that — see `docs/call-diamond-billing-user.md` and `docs/call-diamond-billing-partner.md`. `POST /calls/deduct` is now a no-op kept only for old clients.
- **Gifts** (`src/config/gifts.ts`) are spent from the user's diamond wallet; 50% of the diamond cost is credited to the partner's gift-bonus ledger (`PartnerTransaction`).
- **Wallet** (`src/shared/services/wallet.service.ts`): `PartnerTransaction` is an append-only ledger (gift bonus, fixed pay, withdrawal, withdrawal reversal, admin adjustment) — the balance is always the sum of its lines, nothing is ever edited or deleted. Money earned today becomes withdrawable the next day (IST). A partner requests a payout once her `PayoutAccount` (UPI or bank, bank number/PAN encrypted — `src/common/utils/encryption.ts`) is saved (no separate approval); the Super admin checks each request, pays by hand and marks the `WithdrawalRequest` paid with a bank reference number (UTR), or rejects it (money goes back to her wallet). Every admin money action is written to `AdminActivityLog`.
- Partner KPIs/payout are computed on the fly from `CallLog` + `PartnerTransaction` + `Attendance` for a given day, not stored as a running total.

## Real-time events (Socket.io)

Connect to the same host/port as the HTTP server, authenticating with a JWT from either app:

```js
const socket = io("http://localhost:5000", { auth: { token: "<jwt>" } });
```

Each socket auto-joins a personal room scoped to its role, so events arrive regardless of which screen is open.

| Event (client → server) | Payload                    | Ack response                 |
|--------------------------|-----------------------------|--------------------------------|
| `message:send`            | `{ conversationId, text }`  | `{ message }` or `{ error }`   |
| `call:joined`              | `{ callId, intervalSeconds }` — sent by each side once its Agora join succeeds (`intervalSeconds` is `30` or `60`, the chunk length to bill in; defaults to `60`); billing starts the instant both have sent it | `{ ok: true }` or `{ error }` |
| `call:media_state`         | `{ callId, isCameraOn?, isMicOn? }` — real-to-real ongoing calls only; at least one boolean required. Forwards to the other participant so the app can show camera-off / muted UI | `{ ok: true, state }` or `{ error }` |

| Event (server → client) | Payload                                              |
|--------------------------|--------------------------------------------------------|
| `message:new`              | `{ conversationId, message }` — sent to both sides of a conversation |
| `call:incoming`            | `{ callId, type, caller }` — sent to the partner when a user calls |
| `call:accepted`            | `{ callId }` — sent to the user when the partner accepts |
| `call:declined`            | `{ callId, message }` — sent to the user when the partner declines (`message: "Partner is Busy"`) |
| `call:missed`              | `{ callId }` — sent after the 10s ring timeout if unanswered (or after 10s ring on `!isReal` partners) |
| `call:diamonds_deducted`   | `{ callId, diamondsCharged, diamondBalance, chunkSeconds }` — sent to the user immediately on connect, then every chunk billed |
| `call:earning_credited`    | `{ callId, amountDiamonds, amountInr, chunkSeconds }` — sent to the partner immediately on connect, then every chunk billed |
| `call:ended`               | `{ callId, durationSeconds?, reason }` — sent when the call ends (`hangup`, `connection_lost`, `out_of_diamonds`, `max_duration`, `server_restart`) |
| `call:media_state`         | `{ callId, senderRole, senderId, isCameraOn?, isMicOn?, sentAt }` — real-to-real calls only; sent to the other participant when someone toggles camera or mic |
| `partner:status_changed`   | `{ partnerId, status: "online" \| "offline", timestamp }` — sent to every connected **user** socket whenever a partner's `isOnline` actually flips (via `POST /partners/availability`, or the presence grace-timer after she loses her socket). See `docs/USER_APP_PARTNER_STATUS_INTEGRATION.md` (User app) and `docs/PARTNER_APP_PARTNER_STATUS_NOTE.md` (Partner app, no code changes needed) for the Flutter integration guides. |

See `docs/call-diamond-billing-user.md` (User app) and `docs/call-diamond-billing-partner.md` (Partner app) for the full call + billing flow and what each app must do with `call:joined`.

Sending a message via REST also triggers a `message:new` push to connected sockets, so REST and Socket.io stay in sync. The call events are *only* pushed over Socket.io — the REST endpoints are what actually start/accept/decline/end a call. Likewise, `partner:status_changed` is only a live push (no event replay/history) — the User app should seed current status from the Discover REST endpoints (which already include `isOnline`) and resync them after a reconnect.

## File uploads

Partner ID + selfie images are uploaded via `POST /partners/verification` (multipart/form-data) and stored on local disk under `uploads/partners/`, served statically at `/uploads/partners/<filename>`. Not suitable for a multi-instance deployment as-is (local disk only) — swap for S3/Cloud Storage if you scale beyond one server.

## Project structure

```
src/
  user/           # User-facing app: routes/, controllers/, swagger/
  partner/        # Partner-facing app: routes/, controllers/, swagger/
  admin/          # Admin app: routes/, controllers/, swagger/
  webhooks/       # Inbound webhooks (e.g. Razorpay): routes/, controllers/
  shared/         # Logic used by more than one app
    services/       # Business logic (chat, OTP, wallet, calls, presence, notifications...)
    controllers/    # Handlers shared by user + partner routes (e.g. calls, chat)
  common/         # Cross-cutting, no business logic of its own
    middleware/     # requireAuth/requireUserAuth/requirePartnerAuth/requireAdmin, errorHandler
    utils/          # HttpError, asyncHandler, jwt, encryption, storage (R2), agora, razorpay, onesignal...
    types/          # Express Request augmentation (req.actor, req.userId, req.token)
  models/         # Mongoose schemas (flat, shared by every app)
  config/         # DB connection, diamond packages, gifts catalog, wallet/presence constants, multer upload config
  sockets/        # Socket.io setup and handlers (chat, calls, presence)
  swagger/        # Shared OpenAPI schema components + tag filter helper
  scripts/        # One-off/maintenance scripts (seeding, backfills, migrations) — run manually, not on startup
  server.ts       # App entry point
```

Each of `user/`, `partner/` and `admin/` is a self-contained slice: `routes/` (Express routers + OpenAPI JSDoc), `controllers/` (route handlers), `swagger/` (that app's own `swaggerJsdoc` spec, built from its own routes plus any `shared`/other-app routes it re-exposes — see `src/admin/swagger/admin.swagger.ts` pulling in `user/routes/auth.routes.ts`). Logic needed by more than one slice lives in `shared/`, not duplicated per app. See [DEVELOPMENT.md](./DEVELOPMENT.md) for the conventions to follow when adding to any of this.

## Partner app: environment variables (names only)

Set these in `.env`. Only the first block is required; the rest are optional and turn their feature off quietly when missing.

- Required: `PORT`, `MONGODB_URI`, `JWT_SECRET`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `FILE_BASE_URL`, `AGORA_APP_ID`, `AGORA_APP_CERTIFICATE`, Cloudflare R2 media storage variables (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`, `R2_PUBLIC_URL`)
- Optional push: `ONESIGNAL_PARTNER_APP_ID` + `ONESIGNAL_PARTNER_REST_API_KEY` (partner app's OneSignal app) and `ONESIGNAL_USER_APP_ID` + `ONESIGNAL_USER_REST_API_KEY` (user app's OneSignal app). Set both values of a pair or neither; a missing pair turns push off for that app and the server logs this once at startup. The old `ONESIGNAL_APP_ID` / `ONESIGNAL_REST_API_KEY` still work for the partner app.
- Optional Google login: `GOOGLE_PARTNER_CLIENT_IDS` (comma-separated OAuth client IDs; without it, `POST /partners/auth/google` returns 503)

## Upload moderation (18+ images and videos)

Every image/video upload from the user app, the partner app (chat image, profile/avatar, assets, preview video, videos, reels) and optionally the admin panel is checked **inside this server**, before it is sent to storage or saved. Explicit uploads are deleted and the request ends with `422` (`message` explains why). No external service, API key or quota is used.

- How: the open-source model `Freepik/nsfw_image_detector` (MIT, EVA-02, int8 ONNX in `assets/nsfw/`, see `assets/nsfw/NOTICE.md`) runs through `onnxruntime-node`; `sharp` prepares images; for videos `ffmpeg-static` pulls up to 8 frames (each one fast-seeked) and every frame is checked. Code: `src/common/moderation/`, middleware `src/common/middleware/moderateUploads.ts`.
- The model rates an image as `neutral < low < medium < high` (low = swimwear-type, medium = very revealing, high = explicit). **Risk = chance of medium + high.** An upload is rejected when risk >= `MODERATION_THRESHOLD` (default `0.8`); a video is rejected when at least `MODERATION_VIDEO_MIN_FRAMES` (default 2) checked frames reach it, or one frame is 97%+ sure (so a single odd frame cannot reject a normal video).
- Not scanned: partner verification documents (`idImage`, `selfieImage`) and CSV imports. Admin-panel uploads are scanned only when `MODERATION_SCAN_ADMIN=true`.
- Safe by default: if the model or ffmpeg breaks, uploads are allowed and the error is logged (`MODERATION_FAIL_OPEN=false` rejects with 503 instead). The startup log prints `Upload moderation ready ...` or the load error. Checks run `MODERATION_CONCURRENCY` at a time (default: 2 on a server with 4 or more cores, otherwise 1), others wait. Photos and videos wait in separate lines (videos: `MODERATION_VIDEO_CONCURRENCY`, default 1), so a photo never waits behind a video. A line that already has `MODERATION_MAX_QUEUE_IMAGES` (40) / `MODERATION_MAX_QUEUE_VIDEOS` (6) uploads waiting refuses the next one at once with `429` and a `Retry-After` header, so nobody waits for minutes. The same file sent again is answered from a small in-memory cache.
- **Admin panel control:** `GET` / `PUT /admin/moderation-settings` lets an admin switch the check on/off and set the image limit (`threshold`), the video limit (`videoThreshold`, follows the image limit if not set) and `scanAdmin`, as numbers like `0.8`. Values saved there beat `.env`; `null` clears one back to the `.env`/default value. They apply immediately on the server that saved them and within 30 s on other instances, no restart. Every change is written to the admin activity log (`moderation_settings_update`).
- Tuning from `.env` (all optional, see `.env.example`): `MODERATION_ENABLED`, `MODERATION_THRESHOLD`, `MODERATION_VIDEO_THRESHOLD`, `MODERATION_CONCURRENCY`, `MODERATION_THREADS`, `MODERATION_MAX_FRAMES`.
- Try a threshold on real files: `npm run moderation:score -- <image-video-or-folder>` (prints the four level percentages, the risk and allow/REJECT).
- Cost: roughly 2-3 s per image/frame on one CPU thread, so a video upload adds ~15-20 s of checking. Needs about 1 GB of free RAM. Defaults follow the CPU: the model gets half of the cores (`MODERATION_THREADS`). Measured on 4 cores: 1 thread 2.8 s/image, 2 threads 1.4 s, 4 threads with 2 checks at once 1.2 s. Raising `MODERATION_CONCURRENCY` alone does not speed things up, raise both together.
- Limits: AI is not perfect (a tight-t-shirt selfie can be rated medium); animated GIF/WebP only has its first frame checked; the int8 model file is ~99 MB in git. Keep a Report button for what slips through.

## Partner app: Socket.io events to handle

The partner app connects to Socket.io with its JWT and must handle these events:

- `call:incoming` — a user is calling (ring)
- `call:missed` — a ring ended without an answer
- `call:earning_credited` — live call-pay credit, prepaid per chunk billed (includes `amountInr`); see `docs/call-diamond-billing-partner.md`
- `call:ended` — the call is over; includes `reason` (`hangup`, `connection_lost`, `out_of_diamonds`, `max_duration`, `server_restart`)
- (`call:accepted` and `call:declined` go to the user app only; partners cannot start calls)
- Partners must emit `call:joined` (with `intervalSeconds`) once their Agora join succeeds — billing won't start otherwise, see `docs/call-diamond-billing-partner.md`
- `gift:received` — live gift popup (includes `bonusInr`)
- `notification:new` — a new item for the bell (verification result, missed call, gift)
- `message:new` — new chat message or call summary in a conversation

## Push notifications (OneSignal)

After the partner logs in, the Flutter app must call `OneSignal.login(<partner _id>)`. The backend targets the device by that external ID. Without this call, push notifications do not reach the partner.

The user app must do the same after login: `OneSignal.login(<user _id>)`. Without it, push does not reach the user.

**Chat messages:** every new chat message (text or image, sent over the socket or over REST) is also pushed to the other side of the conversation, whether that is the user or the partner. The push is sent whether or not that side is online (socket connected); the app hides it while that chat is on screen. Nothing is sent when the receiver has blocked the sender (or been blocked). Title is the sender's name, body is the first 80 characters of the text, or "📷 Photo" for an image. `data` is `{ "type": "message", "conversationId": "<id>", "messageId": "<id>", "avatarUrl": "<sender picture, absolute url, omitted if none>" }`: the app opens that conversation when the push is tapped. Priority is high (10). Pushes to the user app also carry `existing_android_channel_id` `partner_messages_v2`, `android_sound` `message_tone` and `ios_sound` `message_tone.wav` (these must exist inside the app).

## Tests

- `npm run test:e2e` — end-to-end checks against a running server (see the comment at the top of `tests/e2e-partner.ts` for the timer settings it expects)
- `npm run test:unit` — push, Google login, and Razorpay checks (no server needed; stubs the external APIs)

See [DEVELOPMENT.md](./DEVELOPMENT.md) for conventions to follow when adding to this backend.
