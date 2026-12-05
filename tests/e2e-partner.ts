// End-to-end checks for the partner backend.
// Assumes the API is running locally with:
//   PRESENCE_GRACE_MS=5000 RING_TIMEOUT_MS=3000 CALL_RECONNECT_GRACE_MS=3000
// and a local test database. Run with: npx tsx tests/e2e-partner.ts
import "dotenv/config";
import { io, Socket } from "socket.io-client";

const BASE = process.env.API_BASE || "http://localhost:5100/api";
const PRESENCE_GRACE_MS = Number(process.env.PRESENCE_GRACE_MS) || 5000;
const CALL_RECONNECT_GRACE_MS = Number(process.env.CALL_RECONNECT_GRACE_MS) || 3000;
const RING_TIMEOUT_MS = Number(process.env.RING_TIMEOUT_MS) || 3000;
const SOCKET_URL = BASE.replace(/\/api$/, "");

type Json = { status: number; body: any };
type Ack = { error?: string; call?: any; channel?: string; token?: string; diamondBalance?: number };

const results: boolean[] = [];
function check(name: string, ok: boolean, detail = ""): void {
  results.push(ok);
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${detail ? ` ${detail}` : ""}`);
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function call(method: string, path: string, token?: string, body?: unknown): Promise<Json> {
  const headers: Record<string, string> = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  let payload: BodyInit | undefined;
  if (body instanceof FormData) {
    payload = body;
  } else if (body !== undefined) {
    headers["content-type"] = "application/json";
    payload = JSON.stringify(body);
  }
  const res = await fetch(`${BASE}${path}`, { method, headers, body: payload });
  const text = await res.text();
  let parsed: any = text;
  try {
    parsed = JSON.parse(text);
  } catch {
    // non-JSON body, keep the text
  }
  return { status: res.status, body: parsed };
}

function connect(token: string): Promise<Socket> {
  const socket = io(SOCKET_URL, { auth: { token }, transports: ["websocket"], forceNew: true });
  return new Promise((resolve, reject) => {
    socket.on("connect", () => resolve(socket));
    socket.on("connect_error", reject);
    setTimeout(() => reject(new Error("socket connect timeout")), 5000);
  });
}

function emitAck(socket: Socket, event: string, payload: unknown): Promise<Ack> {
  return new Promise((resolve) => socket.emit(event, payload, (ack: Ack) => resolve(ack ?? {})));
}

async function loginPartner(email: string): Promise<{ token: string; id: string }> {
  await call("POST", "/partners/auth/email/otp/request", undefined, { email });
  const res = await call("POST", "/partners/auth/email/otp/verify", undefined, { email, otp: "123456" });
  return { token: res.body.token, id: String(res.body.partner._id) };
}

async function submitVerification(token: string): Promise<Json> {
  const form = new FormData();
  form.append("idType", "aadhaar");
  form.append("idImage", new Blob([Buffer.from("id-image")], { type: "image/png" }), "id.png");
  form.append("selfieImage", new Blob([Buffer.from("selfie")], { type: "image/png" }), "selfie.png");
  return call("POST", "/partners/verification", token, form);
}

async function guestUser(): Promise<{ token: string; id: string }> {
  const res = await call("POST", "/auth/guest", undefined, {});
  return { token: res.body.token, id: String(res.body.user._id) };
}

async function adminToken(): Promise<string> {
  const res = await call("POST", "/auth/admin/login", undefined, {
    email: process.env.ADMIN_EMAIL,
    password: process.env.ADMIN_PASSWORD,
  });
  return res.body.token;
}

// Runs one numbered scenario; a thrown error counts as a failed check instead of stopping the run.
async function step(name: string, fn: () => Promise<void>): Promise<void> {
  try {
    await fn();
  } catch (err) {
    check(name, false, `threw: ${(err as Error).message}`);
  }
}

async function main(): Promise<void> {
  const admin = await adminToken();
  const stamp = Date.now();
  const partner = await loginPartner(`e2e.p.${stamp}@test.local`);
  const offlinePartner = await loginPartner(`e2e.q.${stamp}@test.local`);
  const user1 = await guestUser();
  const user2 = await guestUser();
  const giftUser = await guestUser();

  const sockets: Socket[] = [];
  let partnerSocket: Socket | undefined;
  let user1Socket: Socket | undefined;
  let user2Socket: Socket | undefined;

  // 1
  check("1. partner email OTP login works", !!partner.token && !!partner.id);

  // 2
  await step("2. verification gives in_review; online gives 403", async () => {
    const sub = await submitVerification(partner.token);
    const online = await call("POST", "/partners/availability", partner.token, { isOnline: true });
    check(
      "2. verification gives in_review; online gives 403",
      sub.body.partner?.verificationStatus === "in_review" && online.status === 403,
      `status=${sub.body.partner?.verificationStatus} online=${online.status}`
    );
  });
  await submitVerification(offlinePartner.token);

  // 3
  await step("3. admin approves; online gives 200; fixedPayToday 500", async () => {
    await call("POST", `/admin/partners/${partner.id}/approve`, admin);
    await call("POST", `/admin/partners/${offlinePartner.id}/approve`, admin);
    const notes = await call("GET", "/partners/notifications", partner.token);
    const approvedNote = notes.body.notifications?.find((n: any) => n.type === "verification_approved");
    check("3. approval notifies partner (1 unread verification_approved)", notes.body.unreadCount >= 1 && !!approvedNote && approvedNote.readAt === null, `unread=${notes.body.unreadCount}`);
    const online = await call("POST", "/partners/availability", partner.token, { isOnline: true });
    const dash = await call("GET", "/partners/dashboard", partner.token);
    check(
      "3. admin approves; online gives 200; fixedPayToday 500",
      online.status === 200 && dash.body.fixedPayToday === 500,
      `online=${online.status} fixedPayToday=${dash.body.fixedPayToday}`
    );
  });

  // 4 (offlinePartner is approved but never went online)
  await step("4. call to offline partner refused", async () => {
    user2Socket = await connect(user2.token);
    sockets.push(user2Socket);
    const ack = await emitAck(user2Socket, "call:start", { partnerId: offlinePartner.id });
    check("4. call to offline partner gives 'Partner is offline'", ack.error === "Partner is offline", JSON.stringify(ack.error ?? ""));
  });

  // 3b: online over REST with no socket must still go offline after the grace period
  await step("3b. online with no socket goes offline after grace", async () => {
    await call("POST", "/partners/availability", offlinePartner.token, { isOnline: true });
    await sleep(PRESENCE_GRACE_MS + 1500);
    const me = await call("GET", "/partners/me", offlinePartner.token);
    check("3b. online with no socket -> isOnline false after grace", me.body.partner?.isOnline === false, `isOnline=${me.body.partner?.isOnline}`);
  });

  // 5
  await step("5. ring, then missed for both sides", async () => {
    partnerSocket = await connect(partner.token);
    user1Socket = await connect(user1.token);
    sockets.push(partnerSocket, user1Socket);
    // Step 3 put her online with no socket, so the grace rule may have taken her offline. Online again, now with a socket.
    await call("POST", "/partners/availability", partner.token, { isOnline: true });
    const incoming: unknown[] = [];
    const missedPartner: unknown[] = [];
    const missedUser: unknown[] = [];
    partnerSocket.on("call:incoming", (e) => incoming.push(e));
    partnerSocket.on("call:missed", (e) => missedPartner.push(e));
    user1Socket.on("call:missed", (e) => missedUser.push(e));

    const ack = await emitAck(user1Socket, "call:start", { partnerId: partner.id });
    await sleep(300);
    await sleep(RING_TIMEOUT_MS + 1000);
    const hist = await call("GET", "/partners/calls/history?status=missed", partner.token);
    const logged = hist.body.calls?.some((c: any) => String(c._id) === ack.call?._id && c.status === "missed");
    check("5. partner receives call:incoming", incoming.length === 1);
    check(
      "5. both sides get call:missed and CallLog is missed",
      missedPartner.length === 1 && missedUser.length === 1 && !!logged,
      `partnerMissed=${missedPartner.length} userMissed=${missedUser.length} logged=${logged}`
    );
  });

  // 6
  await step("6. accepted call dropped -> connection_lost, billed", async () => {
    const before = await call("GET", "/diamonds/balance", user1.token);
    const ack = await emitAck(user1Socket!, "call:start", { partnerId: partner.id });
    const endedEvents: any[] = [];
    partnerSocket!.on("call:ended", (e) => endedEvents.push(e));
    await emitAck(partnerSocket!, "call:respond", { callId: ack.call?._id, accept: true });
    await sleep(1500);
    user1Socket!.disconnect();
    await sleep(CALL_RECONNECT_GRACE_MS + 1500);
    const ended = endedEvents.find((e) => e.callId === ack.call?._id);
    const hist = await call("GET", "/partners/calls/history?status=completed", partner.token);
    const logged = hist.body.calls?.find((c: any) => String(c._id) === ack.call?._id);
    const after = await call("GET", "/diamonds/balance", user1.token);
    check("6. partner gets call:ended connection_lost", ended?.reason === "connection_lost", JSON.stringify(ended ?? null));
    check("6. CallLog completed, durationSeconds >= 1", logged?.status === "completed" && logged.durationSeconds >= 1);
    check(
      "6. billed up to the disconnect, not the grace window",
      !!logged && logged.durationSeconds < CALL_RECONNECT_GRACE_MS / 1000 + 2,
      `durationSeconds=${logged?.durationSeconds}`
    );
    const again = await emitAck(partnerSocket!, "call:end", { callId: ack.call?._id });
    check("6. no double billing: second end refused", again.error === "Call has already ended", JSON.stringify(again.error ?? ""));
    check(
      "6. user's diamondBalance went down",
      (after.body.diamondBalance ?? 0) < (before.body.diamondBalance ?? 0),
      `before=${before.body.diamondBalance} after=${after.body.diamondBalance}`
    );
  });

  // 7
  await step("7. second caller refused while partner is busy", async () => {
    user1Socket = await connect(user1.token);
    sockets.push(user1Socket);
    const first = await emitAck(user1Socket, "call:start", { partnerId: partner.id });
    await emitAck(partnerSocket!, "call:respond", { callId: first.call?._id, accept: true });
    const second = await emitAck(user2Socket!, "call:start", { partnerId: partner.id });
    check("7. second call gives 'Partner is busy'", second.error === "Partner is busy", JSON.stringify(second.error ?? ""));
    await emitAck(partnerSocket!, "call:end", { callId: first.call?._id });
  });

  // 7b (P1): calls show up in the partner's chat
  await step("7b. missed and answered calls appear in the chat", async () => {
    await emitAck(user1Socket!, "call:start", { partnerId: partner.id });
    await sleep(RING_TIMEOUT_MS + 1000);
    let chats = await call("GET", "/partners/chats", partner.token);
    let conv = chats.body.conversations?.find((c: any) => c.other?.id === user1.id);
    check(
      "7b. missed call: chat shows 'Missed call' and is unread",
      conv?.lastMessage?.text === "Missed call" && conv?.unreadCount >= 1,
      `last=${conv?.lastMessage?.text} unread=${conv?.unreadCount}`
    );

    const missedNotes = await call("GET", "/partners/notifications", partner.token);
    check(
      "7b. missed call creates a call_missed notification",
      missedNotes.body.notifications?.some((n: any) => n.type === "call_missed" && String(n.body).endsWith("tried to call you.")) === true
    );

    const answered = await emitAck(user1Socket!, "call:start", { partnerId: partner.id });
    await emitAck(partnerSocket!, "call:respond", { callId: answered.call?._id, accept: true });
    await sleep(2000);
    await emitAck(partnerSocket!, "call:end", { callId: answered.call?._id });
    chats = await call("GET", "/partners/chats", partner.token);
    conv = chats.body.conversations?.find((c: any) => c.other?.id === user1.id);
    const msgs = await call("GET", `/partners/chats/${conv?.id}/messages`, partner.token);
    const latest = msgs.body.messages?.at(-1);
    check(
      "7b. answered call: last message is a call message with status answered",
      latest?.type === "call" && latest.call?.status === "answered",
      `type=${latest?.type} status=${latest?.call?.status}`
    );
  });

  // 8
  await step("8. gift popup, history and summary", async () => {
    const giftSocket = await connect(giftUser.token);
    sockets.push(giftSocket);
    const popups: any[] = [];
    partnerSocket!.on("gift:received", (e) => popups.push(e));
    const dashBefore = await call("GET", "/partners/dashboard", partner.token);
    const sent = await call("POST", `/discover/${partner.id}/gift`, giftUser.token, { giftId: "rose" });
    await sleep(500);
    const history = await call("GET", "/partners/gifts", partner.token);
    const item = history.body.transactions?.[0];
    const summary = await call("GET", "/partners/gifts/summary", partner.token);
    const dashAfter = await call("GET", "/partners/dashboard", partner.token);
    check("8. partner receives gift:received", sent.status === 201 && popups.length === 1, `sent=${sent.status} popups=${popups.length}`);
    check("8. gift:received and history show bonusInr 5 for a Rose", popups[0]?.bonusInr === 5 && item?.bonusInr === 5,
      `popup=${popups[0]?.bonusInr} history=${item?.bonusInr}`);
    check("8. history shows Rose Gift and sender name", item?.label === "Rose Gift" && !!item?.from?.name, `label=${item?.label}`);
    check("8. dashboard giftBonusToday rises by 5", dashAfter.body.giftBonusToday - dashBefore.body.giftBonusToday === 5,
      `before=${dashBefore.body.giftBonusToday} after=${dashAfter.body.giftBonusToday}`);
    check("8. summary giftsCount >= 1", summary.body.giftsCount >= 1, `giftsCount=${summary.body.giftsCount}`);
    const giftNotes = await call("GET", "/partners/notifications", partner.token);
    const giftNote = giftNotes.body.notifications?.find((n: any) => n.type === "gift_received");
    check("8. gift_received notification says +₹5", giftNote?.body?.startsWith("+₹5 from "), `body=${giftNote?.body}`);
  });

  // 8b: real-time partner:status_changed broadcast to connected users
  await step("8b. partner:status_changed broadcasts online/offline to all connected users", async () => {
    const statusEvents: any[] = [];
    const statusEvents2: any[] = [];
    const onStatus = (e: any) => {
      if (e.partnerId === partner.id) statusEvents.push(e);
    };
    const onStatus2 = (e: any) => {
      if (e.partnerId === partner.id) statusEvents2.push(e);
    };
    user1Socket!.on("partner:status_changed", onStatus);
    user2Socket!.on("partner:status_changed", onStatus2);

    // Partner is online going into this step (from step 5 onward); going offline must emit once.
    await call("POST", "/partners/availability", partner.token, { isOnline: false });
    await sleep(300);
    // A repeat "offline" call is a no-op - must NOT emit a duplicate event.
    await call("POST", "/partners/availability", partner.token, { isOnline: false });
    await sleep(300);
    await call("POST", "/partners/availability", partner.token, { isOnline: true });
    await sleep(300);

    const unauthorized = await call("POST", "/partners/availability", user1.token, { isOnline: true });

    user1Socket!.off("partner:status_changed", onStatus);
    user2Socket!.off("partner:status_changed", onStatus2);

    check(
      "8b. exactly one offline then one online event, no duplicates",
      statusEvents.length === 2 && statusEvents[0].status === "offline" && statusEvents[1].status === "online",
      JSON.stringify(statusEvents)
    );
    check(
      "8b. broadcast reaches every connected user, not just one",
      statusEvents2.length === 2 && statusEvents2[1].status === "online",
      JSON.stringify(statusEvents2)
    );
    check(
      "8b. a user token cannot call the partner availability endpoint",
      unauthorized.status === 401,
      `status=${unauthorized.status}`
    );
  });

  // P3: block, report, and enforcement
  await step("P3. block hides chat, refuses calls and messages; unblock restores", async () => {
    const blockRes = await call("POST", `/partners/blocks/${user1.id}`, partner.token);
    check("P3. block returns blocked true", blockRes.status === 200 && blockRes.body.blocked === true, `status=${blockRes.status}`);

    const blockedCall = await emitAck(user1Socket!, "call:start", { partnerId: partner.id });
    check("P3. blocked user's call gives 'Partner is not available'", blockedCall.error === "Partner is not available", JSON.stringify(blockedCall.error ?? ""));

    const partnerChats = await call("GET", "/partners/chats", partner.token);
    check("P3. partner chat list hides the blocked user", !partnerChats.body.conversations?.some((c: any) => c.other?.id === user1.id));

    const userChats = await call("GET", "/chats", user1.token);
    const convId = userChats.body.conversations?.find((c: any) => c.other?.id === partner.id)?.id;
    const blockedMsg = await emitAck(user1Socket!, "message:send", { conversationId: convId, text: "hello" });
    check("P3. blocked user's message gives 'Message could not be delivered'", blockedMsg.error === "Message could not be delivered", JSON.stringify(blockedMsg.error ?? ""));

    const blockedGift = await call("POST", `/discover/${partner.id}/gift`, user1.token, { giftId: "rose" });
    check("P3. blocked user's gift gives 403 'Partner is not available'", blockedGift.status === 403 && blockedGift.body.message === "Partner is not available", `status=${blockedGift.status}`);

    const report = await call("POST", "/partners/reports", partner.token, { userId: user1.id, reason: "spam", note: "e2e report" });
    check("P3. report created with 201", report.status === 201 && report.body.report?.status === "open", `status=${report.status}`);
    const adminReports = await call("GET", "/admin/reports?status=open", admin);
    check("P3. report appears in admin list", adminReports.body.reports?.some((r: any) => r.user?.id === user1.id && r.reason === "spam") === true);

    const unblock = await call("DELETE", `/partners/blocks/${user1.id}`, partner.token);
    check("P3. unblock returns blocked false", unblock.status === 200 && unblock.body.blocked === false);
    const okCall = await emitAck(user1Socket!, "call:start", { partnerId: partner.id });
    check("P3. after unblock the call works", !okCall.error && !!okCall.call, JSON.stringify(okCall.error ?? ""));
    await emitAck(partnerSocket!, "call:respond", { callId: okCall.call?._id, accept: true });
    await emitAck(partnerSocket!, "call:end", { callId: okCall.call?._id });
  });

  // P4: user reports and blocks a partner, and enforcement
  await step("P4. user report/block a partner: validation, duplicates, admin visibility, enforcement", async () => {
    const badPartnerId = await call("POST", "/users/reports", user2.token, { partnerId: "not-an-id", reason: "spam" });
    check("P4. report with invalid partnerId gives 400", badPartnerId.status === 400, `status=${badPartnerId.status}`);

    const missingReason = await call("POST", "/users/reports", user2.token, { partnerId: partner.id });
    check("P4. report with missing reason gives 400", missingReason.status === 400, `status=${missingReason.status}`);

    const fakePartnerId = "507f1f77bcf86cd799439011";
    const nonExistentPartner = await call("POST", "/users/reports", user2.token, { partnerId: fakePartnerId, reason: "spam" });
    check("P4. report against non-existent partner gives 404", nonExistentPartner.status === 404, `status=${nonExistentPartner.status}`);

    const unauthorizedReport = await call("POST", "/users/reports", undefined, { partnerId: partner.id, reason: "spam" });
    check("P4. report without auth gives 401", unauthorizedReport.status === 401, `status=${unauthorizedReport.status}`);

    const report = await call("POST", "/users/reports", user2.token, { partnerId: partner.id, reason: "spam", note: "e2e user report" });
    check(
      "P4. valid report created with 201, status open",
      report.status === 201 && report.body.report?.status === "open" && report.body.report?.reason === "spam",
      `status=${report.status} body=${JSON.stringify(report.body)}`
    );

    const noNoteReport = await call("POST", "/users/reports", user2.token, { partnerId: offlinePartner.id, reason: "other" });
    check(
      "P4. note is optional",
      noNoteReport.status === 201 && noNoteReport.body.report?.status === "open",
      `status=${noNoteReport.status}`
    );

    const duplicateReport = await call("POST", "/users/reports", user2.token, { partnerId: partner.id, reason: "spam" });
    check("P4. duplicate open report against the same partner gives 409", duplicateReport.status === 409, `status=${duplicateReport.status}`);

    const adminReports = await call("GET", "/admin/reports?status=open", admin);
    const adminReport = adminReports.body.reports?.find((r: any) => r.user?.id === user2.id && r.partner?.id === partner.id);
    check(
      "P4. user-submitted report appears in admin list with reportedBy=user",
      adminReport?.reportedBy === "user" && adminReport?.reason === "spam" && adminReport?.note === "e2e user report",
      JSON.stringify(adminReport ?? null)
    );

    const badBlockId = await call("POST", "/users/blocks/not-an-id", user2.token);
    check("P4. block with invalid partnerId gives 400", badBlockId.status === 400, `status=${badBlockId.status}`);

    const nonExistentBlock = await call("POST", `/users/blocks/${fakePartnerId}`, user2.token);
    check("P4. block against non-existent partner gives 404", nonExistentBlock.status === 404, `status=${nonExistentBlock.status}`);

    const unauthorizedBlock = await call("POST", `/users/blocks/${partner.id}`, undefined);
    check("P4. block without auth gives 401", unauthorizedBlock.status === 401, `status=${unauthorizedBlock.status}`);

    // Create the conversation while unblocked, so there's something for the partner to message into once blocked.
    const greet = await call("POST", "/chats/message", user2.token, { partnerId: partner.id, message: "hi", chatRole: "user" });
    const convId = String(greet.body.conversationId);

    const blockRes = await call("POST", `/users/blocks/${partner.id}`, user2.token);
    check(
      "P4. block returns 200 with partnerId and blocked=true",
      blockRes.status === 200 && blockRes.body.partnerId === partner.id && blockRes.body.blocked === true,
      `status=${blockRes.status} body=${JSON.stringify(blockRes.body)}`
    );

    const alreadyBlocked = await call("POST", `/users/blocks/${partner.id}`, user2.token);
    check(
      "P4. blocking an already-blocked partner is idempotent (still 200, blocked=true)",
      alreadyBlocked.status === 200 && alreadyBlocked.body.blocked === true,
      `status=${alreadyBlocked.status}`
    );

    // Guests sign up with 0 diamonds (pre-existing, unrelated to this feature); top up so the call
    // reaches the block check instead of failing earlier on insufficient balance.
    await call("PATCH", `/admin/users/${user2.id}`, admin, { diamondBalance: 1000 });
    const blockedCall = await emitAck(user2Socket!, "call:start", { partnerId: partner.id });
    check(
      "P4. calling a blocked partner gives 'Partner is not available'",
      blockedCall.error === "Partner is not available",
      JSON.stringify(blockedCall.error ?? "")
    );

    const blockedPartnerMsg = await emitAck(partnerSocket!, "message:send", { conversationId: convId, text: "hello back" });
    check(
      "P4. the blocked partner's message to this user gives 'Message could not be delivered'",
      blockedPartnerMsg.error === "Message could not be delivered",
      JSON.stringify(blockedPartnerMsg.error ?? "")
    );
  });

  // P5: all six report reasons (including "underage", added for Play Store child safety compliance) are accepted
  await step("P5. user report accepts all six reasons and rejects unknown ones", async () => {
    // offlinePartner already has an open report from user2 (from P4); resolve it first so the
    // duplicate-open-report guard doesn't block this step's reports against the same partner.
    const openReports = await call("GET", "/admin/reports?status=open", admin);
    const priorReport = openReports.body.reports?.find((r: any) => r.user?.id === user2.id && r.partner?.id === offlinePartner.id);
    if (priorReport) await call("POST", `/admin/reports/${priorReport.id}/resolve`, admin);

    const reasons = ["underage", "sexual_harassment", "abusive", "spam", "fake_profile", "other"];
    for (const reason of reasons) {
      const res = await call("POST", "/users/reports", user2.token, { partnerId: offlinePartner.id, reason });
      check(
        `P5. reason "${reason}" is accepted (201, status open)`,
        res.status === 201 && res.body.report?.status === "open" && res.body.report?.reason === reason,
        `status=${res.status} body=${JSON.stringify(res.body)}`
      );
      const id = res.body.report?.id;
      if (id) await call("POST", `/admin/reports/${id}/resolve`, admin);
    }

    const invalidReason = await call("POST", "/users/reports", user2.token, { partnerId: offlinePartner.id, reason: "not_a_real_reason" });
    check("P5. unknown reason gives 400", invalidReason.status === 400, `status=${invalidReason.status}`);

    const adminAllReports = await call("GET", "/admin/reports", admin);
    const underageReport = adminAllReports.body.reports?.find(
      (r: any) => r.user?.id === user2.id && r.partner?.id === offlinePartner.id && r.reason === "underage"
    );
    check(
      "P5. underage report is saved and visible in admin listing",
      underageReport?.reportedBy === "user" && underageReport?.status === "resolved",
      JSON.stringify(underageReport ?? null)
    );
  });

  // 9
  await step("9. after all sockets close, partner goes offline; online time counted", async () => {
    const offlineEvents: any[] = [];
    const onOffline = (e: any) => {
      if (e.partnerId === partner.id) offlineEvents.push(e);
    };
    user1Socket!.on("partner:status_changed", onOffline);
    partnerSocket!.disconnect();
    await sleep(PRESENCE_GRACE_MS + 1500);
    user1Socket!.off("partner:status_changed", onOffline);
    const me = await call("GET", "/partners/me", partner.token);
    const dash = await call("GET", "/partners/dashboard", partner.token);
    check("9. isOnline false after grace", me.body.partner?.isOnline === false);
    check("9. online seconds today > 0", dash.body.onlineSecondsToday > 0, `onlineSecondsToday=${dash.body.onlineSecondsToday}`);
    check(
      "9. losing the socket (after grace) broadcasts offline exactly once",
      offlineEvents.length === 1 && offlineEvents[0].status === "offline",
      JSON.stringify(offlineEvents)
    );
  });

  // 10
  await step("10. payout shows fixed pay and gift bonus", async () => {
    const payout = await call("GET", "/partners/payout", partner.token);
    const read = await call("POST", "/partners/notifications/read", partner.token, {});
    check("10. mark all read gives unreadCount 0", read.status === 200 && read.body.unreadCount === 0, JSON.stringify(read.body));
    check(
      "10. payout in rupees: fixedPay 500, giftBonus 5, totalPayout 505",
      payout.body.fixedPay === 500 && payout.body.giftBonus === 5 && payout.body.totalPayout === 505,
      `fixedPay=${payout.body.fixedPay} giftBonus=${payout.body.giftBonus} totalPayout=${payout.body.totalPayout}`
    );
  });

  for (const s of sockets) s.disconnect();
  const passed = results.filter(Boolean).length;
  console.log(`\n${passed}/${results.length} checks passed`);
  process.exit(results.every(Boolean) ? 0 : 1);
}

main().catch((err) => {
  console.error("E2E run failed", err);
  process.exit(1);
});
