import { Server, Socket } from "socket.io";
import { Types } from "mongoose";
import { CallLog, CallStatus } from "../models/CallLog";
import { User } from "../models/User";
import { Partner } from "../models/Partner";
import { getRatePerMinute } from "../shared/services/callRate.service";
import { RING_TIMEOUT_MS } from "../config/presence";
import {
  endOngoingCall,
  FREE_FIRST_CALL_SECONDS,
  hasCallAccess,
  HIDE_TIMER_DIAMONDS_THRESHOLD,
  markStopAfterCurrentMinute,
  postCallOutcomeMessage,
  registerCallJoin,
} from "../shared/services/call.service";
import { notifyPartner } from "../shared/services/notification.service";
import { isBlocked, isBlockedByUser } from "../shared/services/block.service";
import { sendPushToPartner } from "../common/utils/onesignal";
import { HttpError } from "../common/utils/HttpError";
import { ActorRole } from "../common/utils/jwt";
import { generateAgoraToken, uidFromId } from "../common/utils/agora";
import { toAbsoluteMediaUrl } from "../common/utils/storage";
import { room } from "./rooms";
import { clearFakeRingTimer, startFakeRingCall } from "../shared/services/fakePartnerCall.service";
import { findActiveCallEmoji } from "../shared/services/callEmoji.service";
import { getEffectiveFreeCallAvailable } from "../shared/services/deviceFreeTrial.service";

type Actor = { id: string; role: ActorRole };
type Ack = (response: Record<string, unknown>) => void;

// NOTE: ring timers live in process memory. Assumes one backend process (PM2 single instance).
const ringTimers = new Map<string, NodeJS.Timeout>();
const ACTIVE_CALL_STATUSES: CallStatus[] = ["pending", "ongoing"];

function clearRingTimer(callId: string): void {
  const timer = ringTimers.get(callId);
  if (timer) {
    clearTimeout(timer);
    ringTimers.delete(callId);
  }
}

function startRingTimer(io: Server, callId: string, callerId: string, partnerId: string): void {
  const timer = setTimeout(async () => {
    ringTimers.delete(callId);
    try {
      const missed = await CallLog.findOneAndUpdate(
        { _id: callId, status: "pending" },
        { $set: { status: "missed", endedAt: new Date() } },
        { new: true }
      );
      if (!missed) return;
      io.to(room("user", callerId)).emit("call:missed", { callId });
      io.to(room("partner", partnerId)).emit("call:missed", { callId });
      await postCallOutcomeMessage(io, callerId, partnerId, "missed", missed.initiatedBy);
      if (missed.initiatedBy === "user") {
        const caller = await User.findById(callerId).select("name");
        await notifyPartner(partnerId, "call_missed", "Missed call", `${caller?.name ?? "A user"} tried to call you.`, { callId, userId: callerId });
      }
    } catch (err) {
      console.error(`Calls: failed to mark call ${callId} as missed`, err);
    }
  }, RING_TIMEOUT_MS);
  ringTimers.set(callId, timer);
}

// Called on startup: no ring timers survive a restart, so every ringing call is closed as missed.
// Otherwise a newer pending call would stay pending and block the partner as busy.
export async function markStaleRingingCallsMissed(): Promise<void> {
  try {
    await CallLog.updateMany(
      { status: "pending" },
      { $set: { status: "missed", endedAt: new Date() } }
    );
  } catch (err) {
    console.error("Calls: startup sweep for ringing calls failed", err);
  }
}

async function assertPartnerCallable(
  partner: { _id: Types.ObjectId; verificationStatus: string; isOnline: boolean; isHidden?: boolean },
  callerId: Types.ObjectId
): Promise<void> {
  if (partner.verificationStatus !== "approved" || partner.isHidden) throw new HttpError(403, "Partner is not available");
  if (await isBlocked(String(partner._id), String(callerId))) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(String(partner._id), String(callerId))) throw new HttpError(403, "Partner is not available");
  if (!partner.isOnline) throw new HttpError(409, "Partner is offline");
  if (await CallLog.exists({ partnerId: partner._id, status: { $in: ACTIVE_CALL_STATUSES }, isCloudVideo: { $ne: true } })) {
    throw new HttpError(409, "Partner is busy");
  }
  if (await CallLog.exists({ callerId, status: { $in: ACTIVE_CALL_STATUSES } })) {
    throw new HttpError(409, "You are already in a call");
  }
}

async function assertUserCallable(
  user: { _id: Types.ObjectId; diamondBalance: number; freeCallAvailable?: boolean; deviceId?: string; lastDeviceId?: string },
  partnerId: Types.ObjectId
): Promise<void> {
  if (await isBlocked(String(partnerId), String(user._id))) throw new HttpError(403, "User is not available");
  if (await isBlockedByUser(String(partnerId), String(user._id))) throw new HttpError(403, "User is not available");
  if (await CallLog.exists({ callerId: user._id, status: { $in: ACTIVE_CALL_STATUSES } })) {
    throw new HttpError(409, "User is busy");
  }
  if (await CallLog.exists({ partnerId, status: { $in: ACTIVE_CALL_STATUSES }, isCloudVideo: { $ne: true } })) {
    throw new HttpError(409, "You are already in a call");
  }
  user.freeCallAvailable = await getEffectiveFreeCallAvailable(user);
  const ratePerMinute = await getRatePerMinute();
  if (!hasCallAccess(user, ratePerMinute)) {
    throw new HttpError(402, "User does not have enough diamonds for a call");
  }
}

export function registerCallHandlers(io: Server, socket: Socket, actor: Actor) {
  socket.on("call:start", async (payload: { partnerId?: string; userId?: string }, ack?: Ack) => {
    try {
      console.log(`Calls: call:start received from ${actor.role} ${actor.id} (socket ${socket.id}) payload=${JSON.stringify(payload)}`);
      if (actor.role === "user") {
        const { partnerId } = payload || {};
        if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

        const partner = await Partner.findById(partnerId);
        if (!partner) throw new HttpError(404, "Partner not found");

        if (!partner.isReal) {
          const fake = await startFakeRingCall(io, actor.id, partnerId);
          ack?.({
            call: fake.call,
            callId: fake.callId,
            channel: fake.channel,
            token: fake.token,
            uid: fake.uid,
            isRinging: true,
            isReal: false,
            freeCallSeconds: fake.freeCallSeconds,
          });
          return;
        }

        const caller = await User.findById(actor.id);
        if (!caller) throw new HttpError(404, "User not found");
        caller.freeCallAvailable = await getEffectiveFreeCallAvailable(caller);
        const ratePerMinute = await getRatePerMinute();
        if (!hasCallAccess(caller, ratePerMinute)) {
          throw new HttpError(402, "Insufficient diamond balance to start a call");
        }
        await assertPartnerCallable(partner, caller._id);

        const call = await CallLog.create({
          callerId: caller._id,
          partnerId: partner._id,
          type: "video",
          status: "pending",
          initiatedBy: "user",
          requestedAt: new Date(),
        });

        const channel = String(call._id);
        const callerUid = uidFromId(String(caller._id));
        const callerToken = generateAgoraToken(channel, callerUid);

        io.to(room("partner", String(partner._id))).emit("call:incoming", {
          callId: call._id,
          channel,
          caller: { id: caller._id, name: caller.name, avatarUrl: toAbsoluteMediaUrl(caller.avatarUrl || caller.imageUrl) },
        });
        console.log(`Calls: user ${caller._id} started call ${call._id} to partner ${partner._id}`);
        void sendPushToPartner(String(partner._id), {
          title: "Incoming call",
          body: `${caller.name} is calling`,
          data: { type: "call_incoming", callId: String(call._id), channel, caller: { id: String(caller._id), name: caller.name } },
          highPriority: true,
        });
        startRingTimer(io, channel, String(caller._id), String(partner._id));

        ack?.({
          call,
          callId: channel,
          channel,
          token: callerToken,
          uid: callerUid,
          freeCallSeconds: caller.freeCallAvailable ? FREE_FIRST_CALL_SECONDS : 0,
        });
        return;
      }

      if (actor.role === "partner") {
        const { userId } = payload || {};
        if (!userId || !Types.ObjectId.isValid(userId)) throw new HttpError(400, "Valid userId is required");

        const partner = await Partner.findById(actor.id);
        if (!partner) throw new HttpError(404, "Partner not found");
        if (partner.verificationStatus !== "approved" || partner.isHidden) {
          throw new HttpError(403, "Partner is not approved to make calls");
        }

        const callee = await User.findById(userId);
        if (!callee) throw new HttpError(404, "User not found");
        await assertUserCallable(callee, partner._id);

        const call = await CallLog.create({
          callerId: callee._id,
          partnerId: partner._id,
          type: "video",
          status: "pending",
          initiatedBy: "partner",
          requestedAt: new Date(),
        });

        const channel = String(call._id);
        const partnerUid = uidFromId(String(partner._id));
        const partnerToken = generateAgoraToken(channel, partnerUid);

        io.to(room("user", String(callee._id))).emit("call:incoming", {
          callId: call._id,
          channel,
          caller: { id: partner._id, name: partner.name, avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) },
          freeCallSeconds: callee.freeCallAvailable ? FREE_FIRST_CALL_SECONDS : 0,
        });
        console.log(`Calls: partner ${partner._id} started call ${call._id} to user ${callee._id}`);
        startRingTimer(io, channel, String(callee._id), String(partner._id));

        ack?.({
          call,
          callId: channel,
          channel,
          token: partnerToken,
          uid: partnerUid,
          freeCallSeconds: callee.freeCallAvailable ? FREE_FIRST_CALL_SECONDS : 0,
        });
        return;
      }

      throw new HttpError(403, "Only users and partners can start calls");
    } catch (err) {
      const errorMsg = err instanceof HttpError ? err.message : "Failed to start call";
      console.warn(`Calls: call:start error for ${actor.role} ${actor.id}: ${errorMsg}`);
      ack?.({ error: errorMsg });
    }
  });

  socket.on("call:respond", async (payload: { callId?: string; accept?: boolean }, ack?: Ack) => {
    try {
      const { callId, accept } = payload || {};
      if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

      const call = await CallLog.findById(callId);
      if (!call) throw new HttpError(404, "Call not found");

      // The callee is whichever side didn't initiate the call.
      const isCallee =
        (call.initiatedBy === "user" && actor.role === "partner" && String(call.partnerId) === actor.id) ||
        (call.initiatedBy === "partner" && actor.role === "user" && String(call.callerId) === actor.id);
      if (!isCallee) throw new HttpError(403, "Not the callee of this call");
      if (call.status !== "pending") throw new HttpError(400, "Call is not pending");
      console.log(`Calls: call:end received callId=${call._id} status=${call.status} by=${actor.role} ${actor.id}`);
      clearRingTimer(String(call._id));

      const callerRoom = call.initiatedBy === "user" ? room("user", String(call.callerId)) : room("partner", String(call.partnerId));

      if (accept) {
        call.status = "ongoing";
        call.acceptedAt = new Date();
        await call.save();

        const [callerUser, ratePerMinute] = await Promise.all([
          User.findById(call.callerId).select("diamondBalance"),
          getRatePerMinute(),
        ]);
        const diamondBalance = callerUser?.diamondBalance ?? 0;
        const showTimer = diamondBalance <= HIDE_TIMER_DIAMONDS_THRESHOLD;

        const channel = String(call._id);
        const calleeUid = uidFromId(actor.id);
        const calleeToken = generateAgoraToken(channel, calleeUid);
        console.log(
          `Calls: call:respond accepted callId=${channel} by ${actor.role} ${actor.id} diamondBalance=${diamondBalance} showTimer=${showTimer}`
        );

        io.to(callerRoom).emit("call:accepted", {
          callId: call._id,
          channel,
          diamondBalance,
          showTimer,
          lowDiamondThreshold: ratePerMinute,
        });
        ack?.({
          call,
          callId: channel,
          channel,
          token: calleeToken,
          uid: calleeUid,
          diamondBalance,
          showTimer,
          lowDiamondThreshold: ratePerMinute,
        });
      } else {
        call.status = "declined";
        call.endedAt = new Date();
        await call.save();
        console.log(`Calls: call:respond declined callId=${call._id} by ${actor.role} ${actor.id}`);
        io.to(callerRoom).emit("call:declined", { callId: call._id, message: "Partner is Busy" });
        await postCallOutcomeMessage(io, String(call.callerId), String(call.partnerId), "declined", call.initiatedBy);
        ack?.({ call });
      }
    } catch (err) {
      ack?.({ error: err instanceof HttpError ? err.message : "Failed to respond to call" });
    }
  });

  // Client sends this once its Agora SDK reports a successful channel join. Diamond billing only
  // starts once both the user and the partner have confirmed they are connected, then bills the
  // first chunk immediately (prepaid) and repeats every intervalSeconds after that.
  socket.on("call:joined", async (payload: { callId?: string; intervalSeconds?: number }, ack?: Ack) => {
    try {
      if (actor.role !== "user" && actor.role !== "partner") throw new HttpError(403, "Not allowed");

      const { callId, intervalSeconds } = payload || {};
      if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

      const call = await CallLog.findById(callId);
      if (!call) throw new HttpError(404, "Call not found");
      const isCaller = actor.role === "user" && String(call.callerId) === actor.id;
      const isPartner = actor.role === "partner" && String(call.partnerId) === actor.id;
      if (!isCaller && !isPartner) throw new HttpError(403, "Not a participant of this call");
      if (call.status !== "ongoing") throw new HttpError(400, "Call is not ongoing");

      console.log(`Calls: call:joined received callId=${call._id} side=${actor.role} id=${actor.id} interval=${intervalSeconds ?? 60}`);
      await registerCallJoin(io, String(call._id), actor.role, intervalSeconds);
      ack?.({ ok: true });
    } catch (err) {
      ack?.({ error: err instanceof HttpError ? err.message : "Failed to register call join" });
    }
  });

  socket.on("call:end", async (payload: { callId?: string }, ack?: Ack) => {
    try {
      const { callId } = payload || {};
      if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

      const call = await CallLog.findById(callId);
      if (!call) throw new HttpError(404, "Call not found");

      const isCaller = actor.role === "user" && String(call.callerId) === actor.id;
      const isPartner = actor.role === "partner" && String(call.partnerId) === actor.id;
      if (!isCaller && !isPartner) throw new HttpError(403, "Not a participant of this call");
      console.log(`Calls: call:end received callId=${call._id} status=${call.status} by=${actor.role} ${actor.id}`);
      clearRingTimer(String(call._id));
      clearFakeRingTimer(String(call._id));

      if (call.status === "completed" || call.status === "declined" || call.status === "missed") {
        throw new HttpError(400, "Call has already ended");
      }

      if (call.status === "pending") {
        call.status = "declined";
        call.endedAt = new Date();
        await call.save();
        if (!call.isCloudVideo) {
          io.to(room("partner", String(call.partnerId))).emit("call:ended", { callId: call._id });
        }
        io.to(room("user", String(call.callerId))).emit("call:ended", { callId: call._id });
        await postCallOutcomeMessage(io, String(call.callerId), String(call.partnerId), "missed", call.initiatedBy);
        ack?.({ ok: true, cancelled: true, call });
        return;
      }

      const result = await endOngoingCall(io, String(call._id), "hangup");
      if (!result) throw new HttpError(400, "Call has already ended");

      ack?.({ call: result.call, diamondBalance: result.diamondBalance });
    } catch (err) {
      ack?.({ error: err instanceof HttpError ? err.message : "Failed to end call" });
    }
  });

  // User dismissed/closed the low-diamond popup: let the current prepaid minute finish, then end cleanly.
  socket.on("call:decline_continue", async (payload: { callId?: string }, ack?: Ack) => {
    try {
      if (actor.role !== "user") throw new HttpError(403, "Only the caller user can stop after current minute");

      const { callId } = payload || {};
      if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

      const call = await CallLog.findById(callId).select("callerId status");
      if (!call) throw new HttpError(404, "Call not found");
      if (String(call.callerId) !== actor.id) throw new HttpError(403, "Not the caller of this call");
      if (call.status !== "ongoing") throw new HttpError(400, "Call is not ongoing");

      markStopAfterCurrentMinute(String(call._id));
      console.log(`Calls: call:decline_continue callId=${call._id} user=${actor.id}`);
      ack?.({ ok: true, willStopAfterCurrentMinute: true });
    } catch (err) {
      ack?.({ error: err instanceof HttpError ? err.message : "Failed to register call stop preference" });
    }
  });

  // Free live emoji reactions during an ongoing video call (0 diamonds).
  // Real calls allow both user and partner; fake/cloud calls allow only the user.
  let lastEmojiAt = 0;
  socket.on(
    "call:emoji",
    async (payload: { callId?: string; emojiId?: string; emoji?: string }, ack?: Ack) => {
      try {
        if (actor.role !== "user" && actor.role !== "partner") throw new HttpError(403, "Not allowed");

        const nowMs = Date.now();
        if (nowMs - lastEmojiAt < 300) {
          throw new HttpError(429, "Slow down");
        }
        lastEmojiAt = nowMs;

        const { callId, emojiId, emoji } = payload || {};
        if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

        const call = await CallLog.findById(callId).select("callerId partnerId status isCloudVideo");
        if (!call) throw new HttpError(404, "Call not found");
        if (call.status !== "ongoing") throw new HttpError(400, "Call is not ongoing");

        const isCaller = actor.role === "user" && String(call.callerId) === actor.id;
        const isPartner = actor.role === "partner" && String(call.partnerId) === actor.id;
        if (!isCaller && !isPartner) throw new HttpError(403, "Not a participant of this call");
        if (call.isCloudVideo && actor.role !== "user") {
          throw new HttpError(403, "Only the user can send reactions in this call");
        }

        const matched = await findActiveCallEmoji({ emojiId, emoji });
        if (!matched) throw new HttpError(400, "Emoji is not available");

        const reaction = {
          callId: String(call._id),
          emojiId: matched.id,
          emoji: matched.emoji,
          label: matched.label,
          senderRole: actor.role,
          senderId: actor.id,
          sentAt: new Date().toISOString(),
        };

        io.to(room("user", String(call.callerId))).emit("call:emoji", reaction);
        if (!call.isCloudVideo) {
          io.to(room("partner", String(call.partnerId))).emit("call:emoji", reaction);
        }

        ack?.({ ok: true, reaction });
      } catch (err) {
        ack?.({ error: err instanceof HttpError ? err.message : "Failed to send emoji" });
      }
    }
  );

  // Syncs live camera/mic on-off state between participants in real-to-real video calls.
  // Sends the update only to the other side so the app can render a "Camera off" / muted UI.
  socket.on(
    "call:media_state",
    async (payload: { callId?: string; isCameraOn?: unknown; isMicOn?: unknown }, ack?: Ack) => {
      try {
        if (actor.role !== "user" && actor.role !== "partner") throw new HttpError(403, "Not allowed");

        const { callId, isCameraOn, isMicOn } = payload || {};
        if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");

        const hasCamera = isCameraOn !== undefined;
        const hasMic = isMicOn !== undefined;
        if (!hasCamera && !hasMic) {
          throw new HttpError(400, "Provide isCameraOn and/or isMicOn");
        }
        if (hasCamera && typeof isCameraOn !== "boolean") {
          throw new HttpError(400, "isCameraOn must be a boolean");
        }
        if (hasMic && typeof isMicOn !== "boolean") {
          throw new HttpError(400, "isMicOn must be a boolean");
        }

        const call = await CallLog.findById(callId).select("callerId partnerId status isCloudVideo");
        if (!call) throw new HttpError(404, "Call not found");
        if (call.status !== "ongoing") throw new HttpError(400, "Call is not ongoing");
        if (call.isCloudVideo) {
          throw new HttpError(400, "Media state sync is only available for real video calls");
        }

        const isCaller = actor.role === "user" && String(call.callerId) === actor.id;
        const isPartner = actor.role === "partner" && String(call.partnerId) === actor.id;
        if (!isCaller && !isPartner) throw new HttpError(403, "Not a participant of this call");

        const state = {
          callId: String(call._id),
          senderRole: actor.role,
          senderId: actor.id,
          ...(hasCamera && { isCameraOn }),
          ...(hasMic && { isMicOn }),
          sentAt: new Date().toISOString(),
        };

        const targetRoom =
          actor.role === "user"
            ? room("partner", String(call.partnerId))
            : room("user", String(call.callerId));
        io.to(targetRoom).emit("call:media_state", state);

        ack?.({ ok: true, state });
      } catch (err) {
        ack?.({ error: err instanceof HttpError ? err.message : "Failed to update media state" });
      }
    }
  );
}
