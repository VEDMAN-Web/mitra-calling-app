import { Server, Socket } from "socket.io";
import { Types } from "mongoose";
import { CallLog, CallStatus } from "../models/CallLog";
import { User } from "../models/User";
import { Partner } from "../models/Partner";
import { getRatePerMinute } from "../shared/services/callRate.service";
import { RING_TIMEOUT_MS } from "../config/presence";
import { endOngoingCall, postCallOutcomeMessage, registerCallJoin } from "../shared/services/call.service";
import { notifyPartner } from "../shared/services/notification.service";
import { isBlocked, isBlockedByUser } from "../shared/services/block.service";
import { sendPushToPartner } from "../common/utils/onesignal";
import { HttpError } from "../common/utils/HttpError";
import { ActorRole } from "../common/utils/jwt";
import { generateAgoraToken, uidFromId } from "../common/utils/agora";
import { toAbsoluteMediaUrl } from "../common/utils/cloudinary";
import { room } from "./rooms";
import { prepareCloudVideoCall } from "../shared/services/fakePartnerCall.service";

type Actor = { id: string; role: ActorRole };
type Ack = (response: Record<string, unknown>) => void;

// NOTE: ring timers live in process memory. Assumes one backend process (PM2 single instance).
const ringTimers = new Map<string, NodeJS.Timeout>();
const fakeRingTimers = new Map<string, { timer: NodeJS.Timeout; callerId: string }>();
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
  partner: { _id: Types.ObjectId; verificationStatus: string; isOnline: boolean },
  callerId: Types.ObjectId
): Promise<void> {
  if (partner.verificationStatus !== "approved") throw new HttpError(403, "Partner is not available");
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
  user: { _id: Types.ObjectId; diamondBalance: number },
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
  const ratePerMinute = await getRatePerMinute();
  if (user.diamondBalance < ratePerMinute) {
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
          await prepareCloudVideoCall(actor.id, partnerId);
          const fakeCallId = new Types.ObjectId().toString();
          const callerUid = uidFromId(actor.id);
          const callerToken = generateAgoraToken(fakeCallId, callerUid);
          const timer = setTimeout(() => {
            fakeRingTimers.delete(fakeCallId);
            io.to(room("user", actor.id)).emit("call:missed", { callId: fakeCallId });
          }, RING_TIMEOUT_MS);
          fakeRingTimers.set(fakeCallId, { timer, callerId: actor.id });
          console.log(`Calls: fake partner ring ${fakeCallId} started (${RING_TIMEOUT_MS}ms) for user ${actor.id} → partner ${partner._id}`);
          ack?.({
            call: {
              _id: fakeCallId,
              callerId: actor.id,
              partnerId: partner._id,
              type: "video",
              status: "pending",
              initiatedBy: "user",
              requestedAt: new Date(),
            },
            callId: fakeCallId,
            channel: fakeCallId,
            token: callerToken,
            uid: callerUid,
            isRinging: true,
            isReal: false,
          });
          return;
        }

        const caller = await User.findById(actor.id);
        if (!caller) throw new HttpError(404, "User not found");
        const ratePerMinute = await getRatePerMinute();
        if (caller.diamondBalance < ratePerMinute) {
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
          caller: { id: caller._id, name: caller.name, avatarUrl: toAbsoluteMediaUrl(caller.avatarUrl) },
        });
        console.log(`Calls: user ${caller._id} started call ${call._id} to partner ${partner._id}`);
        void sendPushToPartner(String(partner._id), {
          title: "Incoming call",
          body: `${caller.name} is calling`,
          data: { type: "call_incoming", callId: String(call._id), channel, caller: { id: String(caller._id), name: caller.name } },
          highPriority: true,
        });
        startRingTimer(io, channel, String(caller._id), String(partner._id));

        ack?.({ call, callId: channel, channel, token: callerToken, uid: callerUid });
        return;
      }

      if (actor.role === "partner") {
        const { userId } = payload || {};
        if (!userId || !Types.ObjectId.isValid(userId)) throw new HttpError(400, "Valid userId is required");

        const partner = await Partner.findById(actor.id);
        if (!partner) throw new HttpError(404, "Partner not found");
        if (partner.verificationStatus !== "approved") throw new HttpError(403, "Partner is not approved to make calls");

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
        const partnerToken = generateAgoraToken(channel, uidFromId(String(partner._id)));

        io.to(room("user", String(callee._id))).emit("call:incoming", {
          callId: call._id,
          channel,
          caller: { id: partner._id, name: partner.name, avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) },
        });
        console.log(`Calls: partner ${partner._id} started call ${call._id} to user ${callee._id}`);
        startRingTimer(io, channel, String(callee._id), String(partner._id));

        ack?.({ call, channel, token: partnerToken });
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
      clearRingTimer(String(call._id));

      const callerRoom = call.initiatedBy === "user" ? room("user", String(call.callerId)) : room("partner", String(call.partnerId));

      if (accept) {
        call.status = "ongoing";
        call.acceptedAt = new Date();
        await call.save();

        const channel = String(call._id);
        const calleeToken = generateAgoraToken(channel, uidFromId(actor.id));

        io.to(callerRoom).emit("call:accepted", { callId: call._id, channel });
        ack?.({ call, channel, token: calleeToken });
      } else {
        call.status = "declined";
        await call.save();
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

      const fakeRing = fakeRingTimers.get(callId);
      if (fakeRing) {
        if (fakeRing.callerId !== actor.id) throw new HttpError(403, "Not a participant of this call");
        clearTimeout(fakeRing.timer);
        fakeRingTimers.delete(callId);
        ack?.({ ok: true, cancelled: true });
        return;
      }

      const call = await CallLog.findById(callId);
      if (!call) throw new HttpError(404, "Call not found");

      const isCaller = actor.role === "user" && String(call.callerId) === actor.id;
      const isPartner = actor.role === "partner" && String(call.partnerId) === actor.id;
      if (!isCaller && !isPartner) throw new HttpError(403, "Not a participant of this call");
      clearRingTimer(String(call._id));

      if (call.status === "completed" || call.status === "declined" || call.status === "missed") {
        throw new HttpError(400, "Call has already ended");
      }

      if (call.status === "pending") {
        call.status = "declined";
        call.endedAt = new Date();
        await call.save();
        io.to(room("partner", String(call.partnerId))).emit("call:ended", { callId: call._id });
        io.to(room("user", String(call.callerId))).emit("call:ended", { callId: call._id });
        await postCallOutcomeMessage(io, String(call.callerId), String(call.partnerId), "missed", call.initiatedBy);
        ack?.({ call });
        return;
      }

      const result = await endOngoingCall(io, String(call._id), "hangup");
      if (!result) throw new HttpError(400, "Call has already ended");

      ack?.({ call: result.call, diamondBalance: result.diamondBalance });
    } catch (err) {
      ack?.({ error: err instanceof HttpError ? err.message : "Failed to end call" });
    }
  });
}
