# Developer guide

For *what the API does*, see [README.md](./README.md). This doc is for *how to extend it* — the conventions this codebase follows, so new code looks like it belongs.

## Where new code goes

Three self-contained app slices — `src/user/`, `src/partner/`, `src/admin/` — each with `routes/`, `controllers/`, `swagger/`. Put code there only if it's specific to that app.

- Logic more than one slice needs (chat, calls, wallet, OTP, presence, notifications, block/report...) goes in `src/shared/services/`. Controllers in `src/shared/controllers/` are for route handlers literally shared between apps (e.g. calls, chat) — mounted from both `user/routes` and `partner/routes`.
- Cross-cutting plumbing with no business logic (auth middleware, error handling, JWT/encryption/third-party clients, the `Request` type augmentation) goes in `src/common/`.
- Mongoose models are flat under `src/models/` regardless of which app(s) use them — there's no per-app model folder.
- `src/config/` is for constants and setup, not logic: gift/diamond catalogs, wallet thresholds (`MIN_ONLINE_SECONDS_FOR_FIXED_PAY`, `PARTNER_FIXED_DAILY_PAY`), multer config, DB connection.
- `src/scripts/` is one-off/maintenance scripts (seeding, backfills, migrations). They're run manually (`tsx src/scripts/whatever.ts`), never imported or run on startup.

When in doubt: if the same logic would otherwise be copy-pasted into two apps, it belongs in `shared/`, not in both.

## Adding a REST endpoint

1. **Route** (`<app>/routes/<feature>.routes.ts`): an Express `Router`, mounted with the matching auth guard — `router.use(requireUserAuth)` / `requirePartnerAuth` / `requireAdmin` — then each handler wrapped in `asyncHandler(...)`, with an `@openapi` JSDoc block directly above it (copy the shape from a neighboring route in the same file).
2. **Controller** (`<app>/controllers/<feature>.controller.ts`): `async function handler(req: Request, res: Response)` — no `try/catch` for expected failures, just `throw new HttpError(status, message)`; `asyncHandler` forwards it to the global `errorHandler`. Read the actor from `req.userId` / `req.actor` (set by the auth middleware), never re-verify the token yourself.
3. **Service/model**: put any logic reused elsewhere in `shared/services/`; otherwise it's fine inline in the controller for a single-app feature.
4. **Mount it**: add the router to that app's `routes/index.ts` if it's a new file.
5. **Swagger**: the route's own `@openapi` block is enough for that app's spec — each app's `<app>.swagger.ts` globs its own `routes/*.routes.{ts,js}`. If the endpoint should also appear on another app's docs page (like admin pulling in `user/routes/auth.routes.ts` for `/auth/admin/*`), add that file to the other spec's `apis` glob and its tag to `keepTag(...)`.
6. Money fields are always integer **paise** (₹1 = 100 paise) — never floats/rupees in the wire format; convert to rupees only for display-only fields that say `Inr` (e.g. `amountInr`).

## Adding a Mongoose model

Flat file in `src/models/<Name>.ts`: export an `I<Name>` interface extending `Document`, then `const schema = new Schema<I<Name>>({...}, { timestamps: ... })`. Match the existing per-model choice of `timestamps: true` vs `{ createdAt: true, updatedAt: false }` (most append-only/log-like models — `Message`, `Conversation`, `DiamondPackage`, `AdminActivityLog` — only track `createdAt`). A comment above a field is only worth adding when the field's meaning isn't obvious from its name (see `isReal` / `isSelfRegistered` on `Partner` for the pattern).

## Adding a Socket.io event

Handlers live in `src/sockets/` (`chat.socket.ts`, `calls.socket.ts`), registered via `registerCallHandlers(...)` etc. inside `initChatSocket`'s `connection` callback. The socket's `socket.data.actor` (`{ id, role }`) is set once in the `io.use` auth middleware at the top of `chat.socket.ts` — don't re-verify the JWT per event. Document new events in README's "Real-time events" table (client→server and server→client are separate tables) — that table is the only reference the mobile apps have.

Fire-and-forget work off the socket's main path (pushing a notification, a presence write) must catch its own errors and log, never let a rejection escape — see `pushNewMessageIfPartnerOffline`, `sendPushToPartner`, `onActorLostConnection` for the pattern. An unhandled rejection in one of these must not take down the process or block the socket handler.

## Error handling

Throw `HttpError(status, message)` (`src/common/utils/HttpError.ts`) from a controller or service for any expected failure (400/401/402/403/404/409...). Don't call `res.status(...).json(...)` directly for errors — the global `errorHandler` (`src/common/middleware/errorHandler.ts`) is what turns thrown errors into responses, and it also special-cases `multer.MulterError`. Every async route handler must be wrapped in `asyncHandler` or a thrown/rejected error won't reach it.

## Auth

Four guards in `src/common/middleware/auth.ts`: `requireAuth` (any role), `requireUserAuth`, `requirePartnerAuth`, `requireAdmin`. Each extracts the Bearer token, verifies it, checks the blacklist (`tokenBlacklist.service.ts` — logout invalidates a token before its natural expiry), and sets `req.actor`/`req.userId`/`req.token`. Admin auth is JWT-based (`POST /auth/admin/login`, `Admin` collection seeded from `ADMIN_EMAIL`/`ADMIN_PASSWORD`) — there is no API-key header anywhere in this codebase; don't reintroduce one.

## Tests

- `npm run test:e2e` — black-box checks against a *running* server (`tests/e2e-partner.ts`); read the comment at its top for the timer env vars it expects, then `npm run dev` in one terminal and the test in another.
- `npm run test:unit` — `tests/push.unit.ts`, `tests/google.unit.ts`, `tests/razorpay.unit.ts`; no server needed, these stub the external APIs (OneSignal, Google, Razorpay).

Add new checks to whichever file matches what you're testing, following its existing `PASS <description> ...` console-output style — there's no test framework/assertion library here, just scripts that `console.log` a line per check and exit non-zero on failure.

## Keeping docs in sync

If you change a response shape, add/remove an endpoint, change an env var, or add a Socket.io event, update README.md's matching section in the same PR — it's the only reference for the two Flutter apps, not just internal notes. `pm/PROGRESS.md` is the running log of task-by-task implementation status; update it if your workflow is using it for a phased task, otherwise ignore it.
