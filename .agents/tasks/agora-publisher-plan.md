# Implementation Plan — Agora Video Publisher for Fake Partner Calls

## Background and Key Decisions

### Technology choice: Agora Media Pull (REST) instead of FFmpeg + Media Gateway

Agora's **Media Pull** (a.k.a. "cloud player") REST API (`POST /v1/projects/{appId}/cloud-player/players`) accepts a plain HTTPS URL and injects the stream as a live video participant into an RTC channel. This eliminates the need for FFmpeg, an RTMP relay, or the deprecated `addInjectStreamUrl` SDK call. The Cloudinary video URLs in `Partner.videos[]` are HTTPS MP4/HLS URLs — the cloud player accepts them directly. This is the right tool.

The streaming key concept (Agora Media Gateway / RTMP push) is for a *different* direction: pushing from client to CDN. Media Pull is the injection direction needed here.

### Publisher UID strategy

The cloud player's UID in the Agora channel is set by the `uid` field in the Media Pull Create request. We use `AGORA_PUBLISHER_UID` env var (default `999999`). This is well below any `uidFromId`-derived value (which parses the last 8 hex chars of a MongoDB ObjectId — minimum realistic value is several million). Flutter listens for `any` remote user join and renders it; the exact UID value does not matter as long as it is consistent and not used by the caller.

The publisher token for this UID is generated server-side with the existing `generateAgoraToken(channel, publisherUid)` and passed to the Media Pull API. It is never sent to Flutter.

### How billing is preserved exactly

The existing billing machinery in `call.service.ts` is NOT changed. It only requires both `"user"` and `"partner"` sides to have called `registerCallJoin(io, callId, side)`. For fake calls, the `fakePartnerCall.service.ts` calls `registerCallJoin(io, callId, "partner")` immediately after the call log is created as `ongoing`, bypassing the missing real-partner socket.

### Auto-accept mechanism

A new `!partner.isReal` branch in `calls.socket.ts` `call:start` replaces the ring flow for fake partners:
1. Creates `CallLog` with `status: "ongoing"` and `acceptedAt: new Date()` directly (no `"pending"` → ring → `"ongoing"` transition).
2. Calls `startFakePartnerCall(io, call, caller, partner)` from `fakePartnerCall.service.ts`.
3. Returns `{ call, channel, token: callerToken, publisherUid: PUBLISHER_UID }` to Flutter in the ack.

The existing real-partner `call:start` path (the `else` branch) is completely unchanged.

---

## Agora Media Pull REST API Details

### Authentication
All Media Pull requests use **HTTP Basic Auth** (`Base64("customerKey:customerSecret")`).  
Header: `Authorization: Basic <base64(AGORA_CUSTOMER_KEY + ":" + AGORA_CUSTOMER_SECRET)>`

### Create cloud player (inject stream into channel)
```
POST https://api.agora.io/na/v1/projects/{AGORA_APP_ID}/cloud-player/players
Content-Type: application/json
Authorization: Basic <base64_credentials>
X-Request-ID: <uuid>

{
  "player": {
    "streamUrl": "<Cloudinary HTTPS video URL>",
    "channelName": "<callId string>",
    "uid": <PUBLISHER_UID integer>,
    "token": "<publisher RTC token generated server-side>",
    "videoOptions": { "width": 720, "height": 1280, "frameRate": 15, "bitrate": 800, "codec": "H264" }
  }
}
```
Response (200/201): `{ "player": { "id": "<cloudPlayerUUID>", "uid": 999999, "createTs": ..., "status": "running" } }`  
The `player.id` (UUID string) is stored in `agoraPublisher.service.ts` and needed for the Delete call.

### Delete cloud player (stop injection)
```
DELETE https://api.agora.io/na/v1/projects/{AGORA_APP_ID}/cloud-player/players/{cloudPlayerId}
Authorization: Basic <base64_credentials>
X-Request-ID: <uuid>
```
Response: 200 with empty body or `{ "player": { "id": "..." } }`.

**Region note:** `na` is used as the default region. Add `AGORA_REGION` env var (default `"na"`) so operators can switch to `ap`, `eu`, or `cn` without code changes.

---

## Ordered Implementation Steps

- [ ] 1. Add `generatePublisherToken()` and `PUBLISHER_UID` to `src/common/utils/agora.ts`.

      Add two exports. `PUBLISHER_UID` reads `process.env.AGORA_PUBLISHER_UID`, parses to integer, defaults to `999999`. `generatePublisherToken(channelName: string): string` calls the existing `generateAgoraToken(channelName, PUBLISHER_UID)`. No existing exports change.

      **Files:** `src/common/utils/agora.ts`

      **Verify:** `npm run build` — zero TypeScript errors. Import the two new symbols in a scratch line, delete afterward.

---

- [ ] 2. Create `src/shared/services/agoraPublisher.service.ts` — Media Pull session manager.

      This file manages one cloud player per `callId`. It is the only place that calls the Agora Media Pull REST API.

      **Exact function signatures:**

      ```typescript
      export interface PublisherSession {
        callId: string;
        cloudPlayerId: string;   // UUID returned by Agora Media Pull Create
        startedAt: Date;
      }

      // Map keyed by callId. Guards against duplicate publishers.
      const activeSessions = new Map<string, PublisherSession>();

      // Calls Media Pull Create. Returns the session, or null if Agora rejected the request.
      // Does NOT throw — all errors are caught and logged.
      export async function startPublisher(
        callId: string,
        channel: string,
        videoUrl: string
      ): Promise<PublisherSession | null>

      // Calls Media Pull Delete for the callId's cloud player, then removes from map.
      // Idempotent: safe to call if no session exists (logs a warning and returns).
      // Does NOT throw.
      export async function stopPublisher(callId: string): Promise<void>

      // Stops all active sessions. Called from server startup cleanup.
      export async function stopAllPublishers(): Promise<void>
      ```

      **Implementation details for `startPublisher`:**
      - Guard: if `activeSessions.has(callId)`, log warning and return existing session (duplicate prevention).
      - Build `Authorization` header: `"Basic " + Buffer.from(`${AGORA_CUSTOMER_KEY}:${AGORA_CUSTOMER_SECRET}`).toString("base64")`.
      - Build request body per the API spec above.
      - Use Node.js built-in `https` module (`https.request`) or the global `fetch` (Node 18+ — check `tsconfig.json` target). The project has no `axios`. Check package.json — confirmed no axios. Use Node's global `fetch` (available in Node 18+, which is the typical tsx runtime). If `fetch` is unavailable at runtime, fall back to `https.request`.
      - The base URL reads from: `` `https://api.agora.io/${process.env.AGORA_REGION ?? "na"}/v1/projects/${process.env.AGORA_APP_ID}/cloud-player/players` ``
      - On HTTP 200/201: parse `response.player.id`, create `PublisherSession`, store in map, log `"AgoraPublisher: started cloudPlayerId=... for callId=..."`.
      - On HTTP 409 (conflict): a player with this name/channel already exists (possible if previous server crash left a dangling player). Extract the `X-Resource-ID` from response headers if present and attempt a DELETE of the conflicting player, then retry the create once.
      - On any other error: log the status code (do NOT log the token or credentials), return null.
      - Never log `token`, `streamUrl` (may contain auth params), `Authorization` header value, or any credential.

      **Implementation details for `stopPublisher`:**
      - Look up session. If not found, log `"AgoraPublisher: no session for callId=... (already stopped?)"` and return.
      - DELETE `https://api.agora.io/${region}/v1/projects/${appId}/cloud-player/players/${session.cloudPlayerId}`.
      - On HTTP 404: player already gone — log and continue (not an error).
      - On any error: log status code, continue (do not throw).
      - Remove from map regardless.

      **Files:** `src/shared/services/agoraPublisher.service.ts` (new)

      **Verify:** `npm run build` — zero TypeScript errors.

---

- [ ] 3. Create `src/shared/services/fakePartnerCall.service.ts` — fake call orchestration.

      This service wires together: fetching the video URL, calling `registerCallJoin` for the partner side, and launching the publisher.

      **Exact function signatures:**

      ```typescript
      import { Server } from "socket.io";
      import { ICallLog } from "../../models/CallLog";
      import { IPartner } from "../../models/Partner";
      import { IUser } from "../../models/User";

      // Called from calls.socket.ts immediately after the CallLog is created as ongoing.
      // 1. Fetches the next unwatched video URL for this caller from partner.videos[].
      // 2. Calls registerCallJoin(io, callId, "partner") so billing starts when Flutter user joins.
      // 3. Calls startPublisher(callId, channel, videoUrl).
      // 4. Returns the videoUrl chosen (or null if none available — publisher still starts with a placeholder).
      // Does NOT throw — all errors are caught internally.
      export async function startFakePartnerCall(
        io: Server,
        call: ICallLog,
        caller: { _id: Types.ObjectId },
        partner: IPartner
      ): Promise<void>

      // Called when the user ends a fake partner call (from call:end handler).
      // Stops the cloud player, does NOT touch billing (endOngoingCall handles that).
      // Does NOT throw.
      export async function stopFakePartnerCall(callId: string): Promise<void>

      // Called from server.ts startup chain, after endAllOngoingCallsOnStartup.
      // Stops any dangling cloud players that may still be running from before the restart.
      // Does NOT throw.
      export async function stopAllFakePartnerCalls(): Promise<void>
      ```

      **Implementation details for `startFakePartnerCall`:**

      ```typescript
      // 1. Get next unwatched video URL using local logic (do not call the HTTP endpoint):
      const view = await PartnerVideoView.findOne({ userId: String(caller._id), partnerId: String(partner._id) });
      const watched = new Set(view?.watchedUrls ?? []);
      const videoUrl = (partner.videos ?? []).find(url => !watched.has(url)) ?? (partner.videos?.[0] ?? null);

      // 2. Register partner side join so billing starts when Flutter user sends call:joined:
      await registerCallJoin(io, String(call._id), "partner");

      // 3. Start cloud player (non-blocking — publisher failure must NOT crash billing):
      if (videoUrl) {
        const channel = String(call._id);
        void startPublisher(String(call._id), channel, videoUrl).then(session => {
          if (!session) console.error(`AgoraPublisher: failed to start for call ${call._id}`);
        });
      } else {
        console.warn(`FakePartnerCall: partner ${partner._id} has no videos — call ${call._id} will have no video stream`);
      }
      ```

      **Files:** `src/shared/services/fakePartnerCall.service.ts` (new)

      **Verify:** `npm run build` — zero TypeScript errors.

---

- [ ] 4. Modify `src/sockets/calls.socket.ts` — add the fake-partner branch to `call:start` and `call:end`.

      **Change 1 — imports (top of file):** Add two imports:
      ```typescript
      import { PUBLISHER_UID } from "../common/utils/agora";
      import { startFakePartnerCall, stopFakePartnerCall } from "../shared/services/fakePartnerCall.service";
      ```

      **Change 2 — `call:start` handler, inside the `actor.role === "user"` block:**

      Immediately after `await assertPartnerCallable(partner, caller._id)`, add an `if (!partner.isReal)` branch. The existing code after that if-block remains entirely for real partners.

      The fake-partner branch:
      ```typescript
      if (!partner.isReal) {
        // Auto-accept: create the call directly as ongoing (skip ring/respond flow).
        const call = await CallLog.create({
          callerId: caller._id,
          partnerId: partner._id,
          type: "video",
          status: "ongoing",
          initiatedBy: "user",
          requestedAt: new Date(),
          acceptedAt: new Date(),
        });

        const channel = String(call._id);
        const callerToken = generateAgoraToken(channel, uidFromId(String(caller._id)));

        // Start the publisher (fetches video, registers partner join, fires cloud player).
        // This is non-blocking — publisher failure must not block the ack to Flutter.
        void startFakePartnerCall(io, call, caller, partner).catch(err =>
          console.error(`Calls: fake partner call setup failed for ${call._id}`, err)
        );

        console.log(`Calls: fake partner call ${call._id} started for user ${caller._id} → partner ${partner._id}`);
        ack?.({ call, channel, token: callerToken, publisherUid: PUBLISHER_UID });
        return;
      }
      ```

      The real-partner block below (creates pending, rings, sets ring timer) is NOT changed.

      **Change 3 — `call:end` handler:** After `const result = await endOngoingCall(io, String(call._id), "hangup")`, add:
      ```typescript
      // Stop publisher for fake partner calls. No-op for real calls (stopFakePartnerCall
      // checks the activeSessions map and returns immediately if no session exists).
      void stopFakePartnerCall(String(call._id)).catch(err =>
        console.error(`Calls: failed to stop publisher for ${call._id}`, err)
      );
      ```

      This is added only in the `call.status === "ongoing"` branch, right after the `endOngoingCall` result check. The pending-call branch (`call.status === "pending"`) is NOT changed.

      **Files:** `src/sockets/calls.socket.ts`

      **Verify:** `npm run build` — zero TypeScript errors. `npm run test:e2e` — 36/36 pass (existing real-partner call flow unchanged).

---

- [ ] 5. Update `src/server.ts` — add startup cleanup for dangling cloud players.

      In the startup chain (the `.then()` sequence after `connectDB`), add `stopAllFakePartnerCalls` after `endAllOngoingCallsOnStartup`:

      ```typescript
      import { stopAllFakePartnerCalls } from "./shared/services/fakePartnerCall.service";
      ```

      In the chain:
      ```typescript
      .then(() => endAllOngoingCallsOnStartup(io))
      .then(() => stopAllFakePartnerCalls())   // <-- new line
      .then(() => startHeartbeat())
      ```

      This calls `stopPublisher` for every session that survived a crash. On first startup there are none, so it is a no-op.

      **Files:** `src/server.ts`

      **Verify:** `npm run build` — zero TypeScript errors.

---

- [ ] 6. Update `.env.example` — document the three new required env vars.

      Append to `.env.example`:
      ```
      # Agora Media Pull (server-side video injection into RTC channels)
      # Required for fake partner calls. Obtain from Agora Console → RESTful API → Customer ID/Secret.
      AGORA_CUSTOMER_KEY=your_agora_customer_key
      AGORA_CUSTOMER_SECRET=your_agora_customer_secret
      # Publisher UID used in the Agora channel for the cloud player (fake partner).
      # Must be unique across all users. Default 999999 — do not set to 0.
      AGORA_PUBLISHER_UID=999999
      # Agora Media Pull region: na (North America), ap (Asia Pacific), eu (Europe), cn (China)
      AGORA_REGION=na
      ```

      **Files:** `.env.example`

      **Verify:** No build step — just a documentation file.

---

- [ ] 7. Update `pm/PROGRESS.md` — record the new feature.

      Add a new section at the top (under "Current") that documents:
      - What was added (agoraPublisher.service.ts, fakePartnerCall.service.ts, calls.socket.ts changes, server.ts change).
      - New env vars.
      - Architecture summary (Media Pull REST API, no FFmpeg).
      - Files that were NOT changed and why.

      **Files:** `pm/PROGRESS.md`

      **Verify:** No build step.

---

## Flow Diagrams

### Fake partner `call:start` flow (new)
```
Flutter → socket call:start {partnerId}
  → calls.socket.ts: actor.role === "user"
  → fetch Partner, User; check eligibility; assertPartnerCallable
  → partner.isReal === false → FAKE BRANCH:
    → CallLog.create({ status:"ongoing", acceptedAt: now })
    → generateAgoraToken(channel, callerUid)       → callerToken
    → void startFakePartnerCall(io, call, caller, partner)
        → PartnerVideoView lookup → videoUrl
        → registerCallJoin(io, callId, "partner")  → billing armed on user side
        → void startPublisher(callId, channel, videoUrl)
            → generatePublisherToken(channel)      → publisherToken (NEVER sent to Flutter)
            → POST Agora Media Pull /cloud-player/players
                { streamUrl: videoUrl, channelName: channel, uid: PUBLISHER_UID, token: publisherToken }
            → store cloudPlayerId in activeSessions Map
    → ack({ call, channel, token: callerToken, publisherUid: PUBLISHER_UID })

Flutter receives ack → joins Agora channel with callerToken
Flutter emits call:joined
  → registerCallJoin(io, callId, "user")
  → both sides joined → billCallChunk fires → billing starts

Agora cloud player joins channel with PUBLISHER_UID
Flutter receives remote user join event (uid = PUBLISHER_UID)
Flutter displays remote video stream from cloud player
```

### Fake partner `call:end` flow (new)
```
Flutter → socket call:end {callId}
  → calls.socket.ts: endOngoingCall(io, callId, "hangup")
      → clears billing timer
      → CallLog status → "completed"
      → emits call:ended to user room
      → postCallOutcomeMessage (chat message)
  → void stopFakePartnerCall(callId)
      → stopPublisher(callId)
          → DELETE Agora Media Pull /cloud-player/players/{cloudPlayerId}
          → activeSessions.delete(callId)
  → ack({ call, diamondBalance })
```

### Real partner `call:start` flow (UNCHANGED)
The real-partner branch runs only when `partner.isReal === true`. It is structurally identical to what exists today: ring timer, `call:incoming` to partner socket, `call:respond`, billing via dual `call:joined`. No change.

---

## Billing Preservation (Critical)

The billing engine (`call.service.ts`) is **not modified**. The fake call uses it exactly as designed:

| Mechanism | Real call | Fake call |
|---|---|---|
| `CallLog.status` path | `pending` → `ongoing` | `ongoing` directly (acceptedAt set at creation) |
| Partner `call:joined` | partner socket sends it | `registerCallJoin(io, callId, "partner")` server-side in `startFakePartnerCall` |
| User `call:joined` | Flutter socket sends it | Flutter socket sends it (unchanged) |
| Billing start | both joins received | both joins received (same trigger) |
| `endOngoingCall` | called by `call:end` | called by `call:end` (unchanged) |
| Call history | `CallLog` created normally | `CallLog` created normally (different initial status) |
| Diamond deduction | `billCallChunk` per interval | `billCallChunk` per interval (unchanged) |

**No double deduction is possible** because `billingTimers` in `call.service.ts` is keyed by `callId` and guarded with `if (billingTimers.has(callId)) return` before creating the interval.

**No duplicate call history** because `CallLog.create` is called once in `call:start`. The `call:end` → `endOngoingCall` path uses `findOneAndUpdate` with `{ status: "ongoing" }` condition, so it is idempotent.

---

## Edge Cases

| Scenario | Handling |
|---|---|
| Duplicate publisher for same callId | `activeSessions.has(callId)` guard in `startPublisher` returns existing session without creating a new one |
| Agora Media Pull Create returns 409 (conflicting name from prior crash) | `stopPublisher` with the conflicting `X-Resource-ID`, then retry Create once |
| Agora Media Pull Create fails (non-409) | Log the HTTP status code; return null; publisher does not start; call and billing continue normally (user just sees no remote video) |
| Agora Media Pull Delete fails | Log error; remove from activeSessions anyway; cloud player will time out on Agora's side |
| Video URL is null (partner has no videos) | Log warning; skip `startPublisher`; billing still works; Flutter receives `publisherUid` but no remote user will join (acceptable degraded state) |
| Server restart with active fake calls | `endAllOngoingCallsOnStartup` ends the CallLog (billing stops); `stopAllFakePartnerCalls` deletes any cloud players still running on Agora |
| User ends call before cloud player finishes starting | `stopPublisher` on `call:end` removes from map if present; if `startPublisher` resolves after `stopPublisher` has already cleared the map, the resulting session has no corresponding map entry and is not cleaned up — guard: check `activeSessions.has(callId)` after the Agora POST response and immediately call DELETE if the call already ended |
| `partner.isReal === false` but partner has no active socket | Handled by design — fake partners never have sockets. The ring flow is fully skipped. |
| Real partner `call:start` unchanged | The `if (!partner.isReal)` block returns early. The existing real-partner path runs only when `partner.isReal !== false`. |
| `call:end` on a real call | `stopFakePartnerCall(callId)` runs; `activeSessions.has(callId)` is false; function logs a debug note and returns in 1ms. No side effects. |

---

## Files to Create / Modify (Complete List)

| File | Action | What changes |
|---|---|---|
| `src/common/utils/agora.ts` | Modify | Add `PUBLISHER_UID` constant and `generatePublisherToken(channel)` function |
| `src/shared/services/agoraPublisher.service.ts` | Create | Agora Media Pull REST client; `startPublisher`, `stopPublisher`, `stopAllPublishers` |
| `src/shared/services/fakePartnerCall.service.ts` | Create | Fake call orchestration; `startFakePartnerCall`, `stopFakePartnerCall`, `stopAllFakePartnerCalls` |
| `src/sockets/calls.socket.ts` | Modify | Add fake-partner branch in `call:start`; add publisher stop in `call:end` |
| `src/server.ts` | Modify | Add `stopAllFakePartnerCalls()` import and call in startup chain |
| `.env.example` | Modify | Document `AGORA_CUSTOMER_KEY`, `AGORA_CUSTOMER_SECRET`, `AGORA_PUBLISHER_UID`, `AGORA_REGION` |
| `pm/PROGRESS.md` | Modify | Record new feature, files changed, env vars, architecture notes |

## Files NEVER modified

- `src/shared/services/call.service.ts` — billing engine unchanged
- `src/user/controllers/calls.controller.ts` — agora-token endpoint unchanged
- `src/user/controllers/discover.controller.ts` — fallback video API unchanged
- `src/models/*` — no schema changes
- Any route, middleware, authentication file

---

## Build and Verification Commands

```bash
# TypeScript compile — must produce zero errors
npm run build

# Existing e2e suite — all 36 checks must still pass (real partner flow)
npm run test:e2e

# Existing unit suite — all 9 checks must still pass
npm run test:unit
```

Manual verification after deployment:
1. Set `AGORA_CUSTOMER_KEY`, `AGORA_CUSTOMER_SECRET`, `AGORA_PUBLISHER_UID=999999`, `AGORA_REGION=na` in `.env`.
2. Ensure the Agora project has **Media Pull** enabled in Agora Console → RTC Services → Media Pull toggle.
3. Create a fake partner (`isReal: false`) with at least one Cloudinary video URL in `videos[]`.
4. Have the Flutter app start a call to that partner — it should receive `{ call, channel, token, publisherUid: 999999 }` immediately (no ring wait).
5. Verify in Agora Console → Usage that a cloud player appears in the channel.
6. Verify Flutter receives `onUserJoined(uid: 999999)` and renders remote video.
7. End the call in Flutter; verify cloud player disappears from Agora Console.
8. Verify `CallLog` status is `"completed"` with non-zero `durationSeconds` and `diamondsCharged`.
9. Run a real partner call in parallel to confirm the existing flow is unaffected.
