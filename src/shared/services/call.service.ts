// NOTE: call timers live in process memory. Assumes one backend process (PM2 single instance).
import { Server } from "socket.io";
import { CallLog } from "../../models/CallLog";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { PartnerTransaction } from "../../models/PartnerTransaction";
import { CALL_RECONNECT_GRACE_MS } from "../../config/presence";
import { PARTNER_INR_PER_CALL_DIAMOND } from "../../config/diamondPackages";
import { ActorRole } from "../../common/utils/jwt";
import { room } from "../../sockets/rooms";
import { isConnected } from "../../sockets/connections";
import { postSystemCallMessage } from "./chat.service";
import { CallMessageStatus } from "../../models/Message";
import { getRatePerMinute } from "./callRate.service";
import { nextIstDayStart } from "../../common/utils/istDay";
import { roundInr } from "../../common/utils/giftBonus";

export type CallEndReason = "hangup" | "connection_lost" | "out_of_diamonds" | "server_restart";

type CallSide = "user" | "partner";

const BILLING_INTERVAL_MS = 60_000;

// Which sides have joined the Agora channel for a given call. Billing only starts once both have.
const rtcJoins = new Map<string, Set<CallSide>>();
// One repeating per-minute billing timer per ongoing call.
const billingTimers = new Map<string, NodeJS.Timeout>();
// Key format: `${role}:${id}|${callId}`
const reconnectTimers = new Map<string, NodeJS.Timeout>();

function clearBillingTimer(callId: string): void {
  const timer = billingTimers.get(callId);
  if (timer) {
    clearInterval(timer);
    billingTimers.delete(callId);
  }
  rtcJoins.delete(callId);
}

function clearReconnectTimers(callId: string): void {
  for (const [key, timer] of reconnectTimers) {
    if (key.endsWith(`|${callId}`)) {
      clearTimeout(timer);
      reconnectTimers.delete(key);
    }
  }
}

function logError(message: string, err: unknown): void {
  console.error(message, err);
}

// Puts a call summary into the chat and tells both sides. Only called after the call status changed.
export async function postCallOutcomeMessage(
  io: Server,
  userId: string,
  partnerId: string,
  status: CallMessageStatus,
  durationSeconds?: number
): Promise<void> {
  try {
    const { conversation, message } = await postSystemCallMessage(userId, partnerId, status, durationSeconds);
    const payload = { conversationId: String(conversation._id), message };
    io.to(room("user", userId)).emit("message:new", payload);
    io.to(room("partner", partnerId)).emit("message:new", payload);
  } catch (err) {
    logError(`Calls: failed to post call message for user ${userId}`, err);
  }
}

// Ends an ongoing call exactly once. Per-minute diamond billing stops here; past minutes were
// already billed live by billCallMinute as the call went on.
// endedAt is the moment the call really stopped (never before acceptedAt).
export async function endOngoingCall(
  io: Server,
  callId: string,
  reason: CallEndReason,
  endedAtRequested?: Date
): Promise<{ call: unknown; diamondBalance?: number } | null> {
  clearBillingTimer(callId);
  clearReconnectTimers(callId);

  const current = await CallLog.findOne({ _id: callId, status: "ongoing" }).select("acceptedAt");
  if (!current) return null;
  const acceptedAt = current.acceptedAt ?? new Date();
  const requested = endedAtRequested ?? new Date();
  const endedAt = requested.getTime() < acceptedAt.getTime() ? acceptedAt : requested;

  const claimed = await CallLog.findOneAndUpdate(
    { _id: callId, status: "ongoing" },
    { $set: { status: "completed", endedAt } }
  );
  if (!claimed) return null;

  const durationSeconds = Math.max(1, Math.round((endedAt.getTime() - acceptedAt.getTime()) / 1000));

  const caller = await User.findById(claimed.callerId).select("diamondBalance");
  const diamondBalance = caller?.diamondBalance;

  await CallLog.updateOne({ _id: callId }, { $set: { durationSeconds } });
  const call = await CallLog.findById(callId);

  io.to(room("partner", String(claimed.partnerId))).emit("call:ended", { callId: claimed._id, durationSeconds, reason });
  io.to(room("user", String(claimed.callerId))).emit("call:ended", { callId: claimed._id, durationSeconds, reason });
  await postCallOutcomeMessage(io, String(claimed.callerId), String(claimed.partnerId), "answered", durationSeconds);

  return { call, diamondBalance };
}

// Called when a side (user or partner) confirms it has joined the Agora channel for this call.
// Once both sides have joined, starts the per-minute billing loop.
export async function registerCallJoin(io: Server, callId: string, side: CallSide): Promise<void> {
  const joined = rtcJoins.get(callId) ?? new Set<CallSide>();
  joined.add(side);
  rtcJoins.set(callId, joined);

  if (billingTimers.has(callId) || !joined.has("user") || !joined.has("partner")) return;

  const timer = setInterval(() => {
    billCallMinute(io, callId).catch((err) => logError(`Calls: billing tick failed for ${callId}`, err));
  }, BILLING_INTERVAL_MS);
  billingTimers.set(callId, timer);
}

// Bills one minute of an ongoing call: deducts the per-minute rate from the user and credits the
// partner's wallet for it. Ends the call if the user can no longer afford the next minute.
async function billCallMinute(io: Server, callId: string): Promise<void> {
  const call = await CallLog.findOne({ _id: callId, status: "ongoing" }).select("callerId partnerId");
  if (!call) {
    clearBillingTimer(callId);
    return;
  }

  const ratePerMinute = await getRatePerMinute();
  const user = await User.findById(call.callerId);
  if (!user) {
    clearBillingTimer(callId);
    return;
  }

  if (user.diamondBalance < ratePerMinute) {
    await endOngoingCall(io, callId, "out_of_diamonds");
    return;
  }

  user.diamondBalance -= ratePerMinute;
  await user.save();
  await Transaction.create({
    userId: user._id,
    type: "call_deduction",
    amount: -ratePerMinute,
    balanceAfter: user.diamondBalance,
    meta: { partnerId: call.partnerId, callId: call._id, ratePerMinute },
  });
  await CallLog.updateOne({ _id: callId }, { $inc: { diamondsCharged: ratePerMinute } });

  const amountInr = roundInr(ratePerMinute * PARTNER_INR_PER_CALL_DIAMOND);
  await PartnerTransaction.create({
    partnerId: call.partnerId,
    type: "call_pay",
    amountDiamonds: ratePerMinute,
    amountInr,
    amountPaise: Math.round(amountInr * 100),
    availableAt: nextIstDayStart(),
    meta: { userId: String(call.callerId), callId: String(call._id), ratePerMinute },
  });

  io.to(room("user", String(call.callerId))).emit("call:diamonds_deducted", {
    callId: String(call._id),
    diamondsCharged: ratePerMinute,
    diamondBalance: user.diamondBalance,
  });
  io.to(room("partner", String(call.partnerId))).emit("call:earning_credited", {
    callId: String(call._id),
    amountDiamonds: ratePerMinute,
    amountInr,
  });
}

// Called when an actor's last socket closes: their ongoing calls get a reconnect grace period.
// The recorded duration ends at lostAt (the disconnect moment), not at the end of the grace window.
export async function onActorLostConnection(io: Server, role: ActorRole, id: string): Promise<void> {
  if (role !== "user" && role !== "partner") return;
  const lostAt = new Date();
  try {
    const filter = role === "user" ? { callerId: id } : { partnerId: id };
    const calls = await CallLog.find({ ...filter, status: "ongoing" }).select("_id");
    for (const call of calls) {
      const callId = String(call._id);
      const key = `${role}:${id}|${callId}`;
      clearTimeout(reconnectTimers.get(key));
      const timer = setTimeout(() => {
        reconnectTimers.delete(key);
        if (isConnected(role, id)) return;
        endOngoingCall(io, callId, "connection_lost", lostAt).catch((err) =>
          logError(`Calls: connection-lost end failed for ${callId}`, err)
        );
      }, CALL_RECONNECT_GRACE_MS);
      reconnectTimers.set(key, timer);
    }
  } catch (err) {
    logError(`Calls: failed to handle lost connection for ${role} ${id}`, err);
  }
}

// Called when an actor connects again: cancels their pending reconnect timers.
export function onActorConnected(role: ActorRole, id: string): void {
  for (const [key, timer] of reconnectTimers) {
    if (key.startsWith(`${role}:${id}|`)) {
      clearTimeout(timer);
      reconnectTimers.delete(key);
    }
  }
}

// Called on startup: calls that were running before a restart end at their last heartbeat
// (falls back to acceptedAt), so the recorded duration excludes the downtime.
export async function endAllOngoingCallsOnStartup(io: Server): Promise<void> {
  try {
    const calls = await CallLog.find({ status: "ongoing" }).select("_id acceptedAt lastActiveAt");
    for (const call of calls) {
      const callId = String(call._id);
      await endOngoingCall(io, callId, "server_restart", call.lastActiveAt ?? call.acceptedAt).catch((err) =>
        logError(`Calls: startup end failed for ${callId}`, err)
      );
    }
  } catch (err) {
    logError("Calls: startup sweep for ongoing calls failed", err);
  }
}
