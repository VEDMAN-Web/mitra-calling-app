// NOTE: call timers live in process memory. Assumes one backend process (PM2 single instance).
import { Server } from "socket.io";
import { CallLog } from "../../models/CallLog";
import { Partner } from "../../models/Partner";
import { PartnerVideoView } from "../../models/PartnerVideoView";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { PartnerTransaction } from "../../models/PartnerTransaction";
import { CALL_RECONNECT_GRACE_MS, MAX_CLOUD_VIDEO_DURATION_MS } from "../../config/presence";
import { ActorRole } from "../../common/utils/jwt";
import { room } from "../../sockets/rooms";
import { isConnected } from "../../sockets/connections";
import { postSystemCallMessage } from "./chat.service";
import { CallMessageStatus } from "../../models/Message";
import { getCallRates } from "./callRate.service";
import { nextIstDayStart } from "../../common/utils/istDay";
import { roundInr } from "../../common/utils/giftBonus";
import { toAbsoluteMediaUrl } from "../../common/utils/storage";
import { recordPartnerVideoView, selectNextPartnerVideo } from "./partnerArchive.service";
import { stopPublisher } from "./agoraPublisher.service";
import { claimDeviceFreeCallSlot, FREE_CALLS_LIMIT } from "./deviceFreeTrial.service";

export { FREE_CALLS_LIMIT };

export type CallEndReason =
  | "hangup"
  | "connection_lost"
  | "out_of_diamonds"
  | "server_restart"
  | "max_duration"
  | "no_videos";

export const FREE_FIRST_CALL_SECONDS = 20;
export const HIDE_TIMER_DIAMONDS_THRESHOLD = 100;

export function hasCallAccess(
  user: { diamondBalance: number; freeCallAvailable?: boolean },
  ratePerMinute: number
): boolean {
  return Boolean(user.freeCallAvailable) || user.diamondBalance >= ratePerMinute;
}

type CallSide = "user" | "partner";

// The app picks the billing chunk length when it sends call:joined; anything else falls back to 60s.
const VALID_CHUNK_SECONDS = [30, 60];
const DEFAULT_CHUNK_SECONDS = 60;

// Which sides have joined the Agora channel for a given call. Billing only starts once both have.
const rtcJoins = new Map<string, Set<CallSide>>();
// Billing chunk length (seconds) chosen for a call - whichever side's call:joined names one first.
const billingChunkSeconds = new Map<string, number>();
// One repeating billing timer per ongoing call, plus a synchronous lock while the first chunk awaits DB writes.
const billingStarted = new Set<string>();
const billingTimers = new Map<string, NodeJS.Timeout>();
const freeTrialTimers = new Map<string, NodeJS.Timeout>();
// Tracks billed seconds and max-duration auto-disconnect timer for cloud video calls (capped at MAX_CLOUD_VIDEO_DURATION_MS).
const cloudBilledSeconds = new Map<string, number>();
const maxDurationTimers = new Map<string, NodeJS.Timeout>();
// Calls where the user dismissed/closed the low-diamond prompt: finish the current prepaid minute, then end.
const stopAfterCurrentChunkCalls = new Set<string>();
// Key format: `${role}:${id}|${callId}`
const reconnectTimers = new Map<string, NodeJS.Timeout>();

export function markStopAfterCurrentMinute(callId: string): void {
  stopAfterCurrentChunkCalls.add(callId);
}

function clearBillingTimer(callId: string): void {
  const timer = billingTimers.get(callId);
  if (timer) {
    clearInterval(timer);
    billingTimers.delete(callId);
  }
  const freeTimer = freeTrialTimers.get(callId);
  if (freeTimer) {
    clearTimeout(freeTimer);
    freeTrialTimers.delete(callId);
  }
  const capTimer = maxDurationTimers.get(callId);
  if (capTimer) {
    clearTimeout(capTimer);
    maxDurationTimers.delete(callId);
  }
  billingStarted.delete(callId);
  cloudBilledSeconds.delete(callId);
  rtcJoins.delete(callId);
  billingChunkSeconds.delete(callId);
  stopAfterCurrentChunkCalls.delete(callId);
}

export function scheduleCloudVideoCap(io: Server, callId: string, delayMs: number): void {
  const existing = maxDurationTimers.get(callId);
  if (existing) clearTimeout(existing);
  const capTimer = setTimeout(() => {
    endOngoingCall(io, callId, "max_duration").catch((err) =>
      logError(`Calls: max duration end failed for ${callId}`, err)
    );
  }, delayMs);
  maxDurationTimers.set(callId, capTimer);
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
  callerRole: "user" | "partner",
  durationSeconds?: number
): Promise<void> {
  try {
    const { conversation, message } = await postSystemCallMessage(userId, partnerId, status, callerRole, durationSeconds);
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

  // Ensure any Agora Cloud Player stream tied to this call stops regardless of end reason
  // (hangup, out_of_diamonds, connection_lost, or server_restart).
  void stopPublisher(callId);

  const durationSeconds = Math.max(1, Math.round((endedAt.getTime() - acceptedAt.getTime()) / 1000));
  console.log(`Calls: ended callId=${callId} reason=${reason} durationSeconds=${durationSeconds} isCloudVideo=${Boolean(claimed.isCloudVideo)}`);

  const caller = await User.findById(claimed.callerId).select("diamondBalance");
  const diamondBalance = caller?.diamondBalance;

  await CallLog.updateOne({ _id: callId }, { $set: { durationSeconds } });
  const call = await CallLog.findById(callId);

  if (!claimed.isCloudVideo) {
    io.to(room("partner", String(claimed.partnerId))).emit("call:ended", { callId: claimed._id, durationSeconds, reason });
  }
  io.to(room("user", String(claimed.callerId))).emit("call:ended", {
    callId: claimed._id,
    durationSeconds,
    reason,
    ...(diamondBalance !== undefined && { diamondBalance }),
  });
  await postCallOutcomeMessage(io, String(claimed.callerId), String(claimed.partnerId), "answered", claimed.initiatedBy, durationSeconds);

  return { call, diamondBalance };
}

// Called when a side (user or partner) confirms it has joined the Agora channel for this call.
// Once both sides have joined: bills the first chunk immediately (prepaid), then repeats every
// chunkSeconds for as long as the call stays ongoing. chunkSeconds is whichever valid value
// (30 or 60) is named first by either side's call:joined; defaults to 60 if neither names one.
export async function registerCallJoin(
  io: Server,
  callId: string,
  side: CallSide,
  intervalSeconds?: number
): Promise<void> {
  if (
    intervalSeconds !== undefined &&
    VALID_CHUNK_SECONDS.includes(intervalSeconds) &&
    !billingChunkSeconds.has(callId)
  ) {
    billingChunkSeconds.set(callId, intervalSeconds);
  }

  const joined = rtcJoins.get(callId) ?? new Set<CallSide>();
  joined.add(side);
  rtcJoins.set(callId, joined);

  if (billingStarted.has(callId) || billingTimers.has(callId) || !joined.has("user") || !joined.has("partner")) return;
  billingStarted.add(callId);

  const chunkSeconds = billingChunkSeconds.get(callId) ?? DEFAULT_CHUNK_SECONDS;

  const startPaidBilling = async (isCloudVideo: boolean): Promise<void> => {
    const preJoinCap = maxDurationTimers.get(callId);
    if (preJoinCap) {
      clearTimeout(preJoinCap);
      maxDurationTimers.delete(callId);
    }

    const stillOngoing = await billCallChunk(io, callId, chunkSeconds);
    if (!stillOngoing) {
      billingStarted.delete(callId);
      return;
    }

    if (isCloudVideo) {
      scheduleCloudVideoCap(io, callId, MAX_CLOUD_VIDEO_DURATION_MS);
    }

    const timer = setInterval(() => {
      billCallChunk(io, callId, chunkSeconds).catch((err) => logError(`Calls: billing tick failed for ${callId}`, err));
    }, chunkSeconds * 1000);
    billingTimers.set(callId, timer);
  };

  try {
    const ongoingCall = await CallLog.findOne({ _id: callId, status: "ongoing" }).select("callerId partnerId isCloudVideo");
    if (!ongoingCall) {
      clearBillingTimer(callId);
      return;
    }

    // Use up one of the new user's free calls only once the call actually connects.
    const claimedFreeUser = await User.findOneAndUpdate(
      { _id: ongoingCall.callerId, freeCallAvailable: true },
      { $inc: { freeCallsUsed: 1 } },
      { returnDocument: "after" }
    ).select("_id freeCallsUsed deviceId lastDeviceId");

    if (claimedFreeUser) {
      const devId = claimedFreeUser.lastDeviceId || claimedFreeUser.deviceId;
      if (devId) {
        const deviceClaimed = await claimDeviceFreeCallSlot(devId, Math.max(0, claimedFreeUser.freeCallsUsed - 1));
        if (!deviceClaimed) {
          await User.updateOne(
            { _id: ongoingCall.callerId },
            { $set: { freeCallAvailable: false }, $inc: { freeCallsUsed: -1 } }
          );
          await startPaidBilling(Boolean(ongoingCall.isCloudVideo));
          return;
        }
      }

      if (claimedFreeUser.freeCallsUsed >= FREE_CALLS_LIMIT) {
        await User.updateOne({ _id: ongoingCall.callerId }, { $set: { freeCallAvailable: false } });
      }

      await CallLog.updateOne(
        { _id: callId },
        { $set: { isFreeTrial: true, freeTrialSeconds: FREE_FIRST_CALL_SECONDS } }
      );

      const freePayload = { callId, freeCallSeconds: FREE_FIRST_CALL_SECONDS };
      io.to(room("user", String(ongoingCall.callerId))).emit("call:free_trial_started", freePayload);
      if (!ongoingCall.isCloudVideo) {
        io.to(room("partner", String(ongoingCall.partnerId))).emit("call:free_trial_started", freePayload);
      }

      const preJoinCap = maxDurationTimers.get(callId);
      if (preJoinCap) {
        clearTimeout(preJoinCap);
        maxDurationTimers.delete(callId);
      }

      const freeTimer = setTimeout(() => {
        freeTrialTimers.delete(callId);
        void endOngoingCall(io, callId, "max_duration").catch((err) =>
          logError(`Calls: free-trial end failed for ${callId}`, err)
        );
      }, FREE_FIRST_CALL_SECONDS * 1000);
      freeTrialTimers.set(callId, freeTimer);
      return;
    }

    await startPaidBilling(Boolean(ongoingCall.isCloudVideo));
  } catch (err) {
    billingStarted.delete(callId);
    throw err;
  }
}

// Bills one chunk of an ongoing call, upfront (prepaid): deducts the chunk's diamond cost from the
// user and credits the partner's wallet for it. Ends the call if the user can't afford the chunk.
// Returns whether the call is still ongoing after billing.
async function billCallChunk(io: Server, callId: string, chunkSeconds: number): Promise<boolean> {
  const call = await CallLog.findOne({ _id: callId, status: "ongoing" }).select("callerId partnerId isCloudVideo");
  if (!call) {
    clearBillingTimer(callId);
    return false;
  }

  if (stopAfterCurrentChunkCalls.has(callId)) {
    stopAfterCurrentChunkCalls.delete(callId);
    await endOngoingCall(io, callId, "out_of_diamonds");
    return false;
  }

  const maxCloudVideoSeconds = Math.floor(MAX_CLOUD_VIDEO_DURATION_MS / 1000);
  if (call.isCloudVideo && (cloudBilledSeconds.get(callId) ?? 0) >= maxCloudVideoSeconds) {
    await endOngoingCall(io, callId, "max_duration");
    return false;
  }

  let nextCloudVideo: {
    videoUrl: string;
    rawUrl: string;
    partnerVideos: string[];
    shouldResetWatched: boolean;
    allVideosWatched: boolean;
    remainingVideos: number;
  } | null = null;

  if (call.isCloudVideo && (cloudBilledSeconds.get(callId) ?? 0) > 0) {
    const [partner, view] = await Promise.all([
      Partner.findById(call.partnerId).select("_id videos"),
      PartnerVideoView.findOne({ userId: call.callerId, partnerId: call.partnerId }).select("watchedUrls"),
    ]);
    const videos = partner?.videos ?? [];
    if (!partner || videos.length === 0) {
      await endOngoingCall(io, callId, "no_videos");
      return false;
    }
    const nextVideo = selectNextPartnerVideo(view, videos, { allowLoop: false });
    if (!nextVideo) {
      await endOngoingCall(io, callId, "no_videos");
      return false;
    }
    nextCloudVideo = {
      videoUrl: toAbsoluteMediaUrl(nextVideo.videoUrl) ?? nextVideo.videoUrl,
      rawUrl: nextVideo.videoUrl,
      partnerVideos: videos,
      shouldResetWatched: nextVideo.shouldResetWatched,
      allVideosWatched: false,
      remainingVideos: nextVideo.remainingVideos,
    };
  }

  const { ratePerMinute, partnerInrPerCallDiamond } = await getCallRates();
  const diamondsForChunk = Math.round((ratePerMinute * chunkSeconds) / 60);

  const user = await User.findById(call.callerId);
  if (!user) {
    clearBillingTimer(callId);
    return false;
  }

  if (user.diamondBalance < diamondsForChunk) {
    await endOngoingCall(io, callId, "out_of_diamonds");
    return false;
  }

  user.diamondBalance -= diamondsForChunk;
  await user.save();
  await Transaction.create({
    userId: user._id,
    type: "call_deduction",
    amount: -diamondsForChunk,
    balanceAfter: user.diamondBalance,
    meta: { partnerId: call.partnerId, callId: call._id, diamondsForChunk, chunkSeconds },
  });
  await CallLog.updateOne(
    { _id: callId },
    {
      $inc: { diamondsCharged: diamondsForChunk },
      ...(nextCloudVideo && { $set: { videoUrl: nextCloudVideo.videoUrl } }),
    }
  );
  console.log(
    `Calls: billed callId=${callId} chunk=${chunkSeconds}s deducted=${diamondsForChunk} balanceAfter=${user.diamondBalance} isCloudVideo=${Boolean(call.isCloudVideo)}`
  );
  if (call.isCloudVideo) {
    cloudBilledSeconds.set(callId, (cloudBilledSeconds.get(callId) ?? 0) + chunkSeconds);
  }

  if (nextCloudVideo) {
    await recordPartnerVideoView(call.callerId, call.partnerId, nextCloudVideo.rawUrl, nextCloudVideo.partnerVideos, {
      resetCycle: nextCloudVideo.shouldResetWatched,
    });
    io.to(room("user", String(call.callerId))).emit("call:next_video", {
      callId: String(call._id),
      videoUrl: nextCloudVideo.videoUrl,
      allVideosWatched: false,
      remainingVideos: nextCloudVideo.remainingVideos,
    });
  }

  const isLowDiamonds = user.diamondBalance <= ratePerMinute;
  const showTimer = user.diamondBalance <= HIDE_TIMER_DIAMONDS_THRESHOLD;

  io.to(room("user", String(call.callerId))).emit("call:diamonds_deducted", {
    callId: String(call._id),
    diamondsCharged: diamondsForChunk,
    diamondBalance: user.diamondBalance,
    chunkSeconds,
    showTimer,
    isLowDiamonds,
    lowDiamondThreshold: ratePerMinute,
  });

  if (isLowDiamonds) {
    io.to(room("user", String(call.callerId))).emit("call:low_diamonds", {
      callId: String(call._id),
      diamondBalance: user.diamondBalance,
      requiredDiamonds: ratePerMinute,
      message: `Tamari pase ${user.diamondBalance} diamond baki che, continue karvu che?`,
    });
  }

  if (!call.isCloudVideo) {
    const amountInr = roundInr(diamondsForChunk * partnerInrPerCallDiamond);
    await PartnerTransaction.create({
      partnerId: call.partnerId,
      type: "call_pay",
      amountDiamonds: diamondsForChunk,
      amountInr,
      amountPaise: Math.round(amountInr * 100),
      availableAt: nextIstDayStart(),
      meta: { userId: String(call.callerId), callId: String(call._id), diamondsForChunk, chunkSeconds },
    });

    io.to(room("partner", String(call.partnerId))).emit("call:earning_credited", {
      callId: String(call._id),
      amountDiamonds: diamondsForChunk,
      amountInr,
      chunkSeconds,
    });
  }

  return true;
}

// Called when an actor's last socket closes: their ongoing calls get a reconnect grace period.
// The recorded duration ends at lostAt (the disconnect moment), not at the end of the grace window.
export async function onActorLostConnection(io: Server, role: ActorRole, id: string): Promise<void> {
  if (role !== "user" && role !== "partner") return;
  const lostAt = new Date();
  try {
    const filter = role === "user" ? { callerId: id } : { partnerId: id, isCloudVideo: { $ne: true } };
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
