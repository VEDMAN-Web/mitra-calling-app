# PM Review — partner-backend (v6)

Last reviewed commit: `57372be` (30 Nov 2026, 15:30 IST). This replaces v5.

## Verdicts
| Task | Verdict |
|---|---|
| P1 Calls in chat | APPROVED |
| P2 Notifications | APPROVED |
| P3 Block and report | APPROVED. Blocked users are never told; the fake endpoints are untouched. |
| P4 OneSignal | APPROVED. No key is logged; push turns off cleanly. |
| P5 Google login | APPROVED |
| P6 README + tests | CHANGES NEEDED (2 small items below) |

The PM checked: build passes, `.env.example` has placeholders only, and every User-app endpoint keeps its shape.

## Changes needed (time limit: 15 min)
1. **Crash risk: unhandled promise rejection.** `pushNewMessageIfPartnerOffline` (`notification.service.ts`) calls `User.findById` with no try/catch, and `chat.socket.ts` calls it with `void`. If that database call ever fails, the promise rejects with nobody listening, and Node 20 **kills the whole server process** on unhandled rejections. Wrap the function body in try/catch and log, exactly like `notifyPartner`.
   Then grep every `void <asyncFn>(...)` call in `src/` and confirm each of those functions catches its own errors. List them in `PROGRESS.md`.
2. **README wording:** `call:accepted` and `call:declined` are sent to the **user**, not the partner (partners cannot start calls). Fix that line, or remove them from the partner list.

Then `npm run build`, run both test commands, mark P6 `READY FOR REVIEW`, and **stop**. After the PM approves, Phase 2 is done. Do not start anything else.
