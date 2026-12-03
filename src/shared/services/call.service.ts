// NOTE: call timers live in process memory. Assumes one backend process (PM2 single instance).
import { Server } from "socket.io";
import { CallLog } from "../../models/CallLog";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { Transaction } from "../../models/Transaction";
import { getRatePerMinute } from "./callRate.service";
import { CALL_RECONNECT_GRACE_MS } from "../../config/presence";
import { ActorRole } from "../../common/utils/jwt";
import { room } from "../../sockets/rooms";
import { isConnected } from "../../sockets/connections";
import { postSystemCallMessage } from "./chat.service";
import { CallMessageStatus } from "../../models/Message";

export type CallEndReason = "hangup" | "connection_lost" | "out_of_diamonds" | "server_restart";

// Node timers overflow past ~24.8 days, so longer limits are capped.
const MAX_TIMER_MS = 2_147_483_647;

const limitTimers = new Map<string, NodeJS.Timeout>();
// Key format: `${role}:${id}|${callId}`
const reconnectTimers = new Map<string, NodeJS.Timeout>();

function clearLimitTimer(callId: string): void {
  const timer = limitTimers.get(callId);
  if (timer) {
    clearTimeout(timer);
    limitTimers.delete(callId);
  }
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

// Ends an ongoing call exactly once. Only the update that flips ongoing -> completed may bill.
// endedAt is the moment the call really stopped (never before acceptedAt, so billing is at least 1 s).
export async function endOngoingCall(
  io: Server,
  callId: string,
  reason: CallEndReason,
  endedAtRequested?: Date
): Promise<{ call: unknown; diamondBalance?: number } | null> {
  clearLimitTimer(callId);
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

  let diamondBalance: number | undefined;
  let diamondsCharged = 0;
  const caller = await User.findById(claimed.callerId);
  if (caller) {
    const partner = await Partner.findById(claimed.partnerId).select("isVip");
    const ratePerMinute = await getRatePerMinute(partner?.isVip ?? false);
    const minutesBilled = Math.ceil(durationSeconds / 60);
    const fullCost = minutesBilled * ratePerMinute;
    diamondsCharged = Math.min(fullCost, caller.diamondBalance);

    caller.diamondBalance -= diamondsCharged;
    await caller.save();

    await Transaction.create({
      userId: caller._id,
      type: "call_deduction",
      amount: -diamondsCharged,
      balanceAfter: caller.diamondBalance,
      meta: { callId: claimed._id, type: claimed.type, durationSeconds },
    });
    diamondBalance = caller.diamondBalance;
  }

  await CallLog.updateOne({ _id: callId }, { $set: { durationSeconds, diamondsCharged } });
  const call = await CallLog.findById(callId);

  io.to(room("partner", String(claimed.partnerId))).emit("call:ended", { callId: claimed._id, durationSeconds, reason });
  io.to(room("user", String(claimed.callerId))).emit("call:ended", { callId: claimed._id, durationSeconds, reason });
  await postCallOutcomeMessage(io, String(claimed.callerId), String(claimed.partnerId), "answered", durationSeconds);

  return { call, diamondBalance };
}

// Starts the countdown to the point where the caller runs out of diamonds.
export function scheduleDiamondLimit(io: Server, callId: string, diamondBalance: number, ratePerMinute: number): void {
  const maxSeconds = Math.floor(diamondBalance / ratePerMinute) * 60;
  const timer = setTimeout(() => {
    limitTimers.delete(callId);
    endOngoingCall(io, callId, "out_of_diamonds").catch((err) => logError(`Calls: out-of-diamonds end failed for ${callId}`, err));
  }, Math.min(maxSeconds * 1000, MAX_TIMER_MS));
  limitTimers.set(callId, timer);
}

// Called when an actor's last socket closes: their ongoing calls get a reconnect grace period.
// The call is billed up to lostAt (the disconnect moment), not up to the end of the grace window.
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
// (falls back to acceptedAt), so the downtime is not billed.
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
