import { Server } from "socket.io";
import { Types } from "mongoose";
import { CallInitiator, CallLog, CallStatus, ICallLog } from "../../models/CallLog";
import { Partner } from "../../models/Partner";
import { User } from "../../models/User";
import { PartnerVideoView } from "../../models/PartnerVideoView";
import { HttpError } from "../../common/utils/HttpError";
import { generateAgoraToken, uidFromId, PUBLISHER_UID } from "../../common/utils/agora";
import { isBlocked, isBlockedByUser } from "./block.service";
import { getRatePerMinute } from "./callRate.service";
import { MAX_CLOUD_VIDEO_DURATION_MS, RING_TIMEOUT_MS } from "../../config/presence";
import {
  FREE_FIRST_CALL_SECONDS,
  hasCallAccess,
  HIDE_TIMER_DIAMONDS_THRESHOLD,
  postCallOutcomeMessage,
  registerCallJoin,
  scheduleCloudVideoCap,
} from "./call.service";
import { stopPublisher, stopAllPublishers } from "./agoraPublisher.service";
import { toAbsoluteMediaUrl } from "../../common/utils/storage";
import { room } from "../../sockets/rooms";
import { recordPartnerVideoView, resolvePartnerArchiveState } from "./partnerArchive.service";

const ACTIVE_CALL_STATUSES: CallStatus[] = ["pending", "ongoing"];
// Buffer above client ring duration (~10s) so backend does not emit call:missed right as Flutter upgrades via /agora-token.
const FAKE_RING_TIMEOUT_MS = RING_TIMEOUT_MS + 15_000;
// Tracks active ring safety timeouts for non-real partner calls so connect/cancel can stop them cleanly.
const fakeRingTimers = new Map<string, NodeJS.Timeout>();

export function clearFakeRingTimer(callId: string): void {
  const timer = fakeRingTimers.get(callId);
  if (timer) {
    clearTimeout(timer);
    fakeRingTimers.delete(callId);
  }
}

export interface CloudVideoCallResult {
  call: ICallLog;
  callId: string;
  channel: string;
  token: string;
  uid: number;
  publisherUid: number;
  videoUrl: string;
  isDirectVideo: boolean;
  isFreeTrial: boolean;
  freeCallSeconds: number;
  diamondBalance: number;
  showTimer: boolean;
  lowDiamondThreshold: number;
  allVideosWatched: boolean;
  remainingVideos: number;
}

/**
 * Validates whether a user can start a cloud-video call with this partner and returns the next
 * unwatched video URL along with how many unwatched videos will remain afterward.
 */
export async function prepareCloudVideoCall(
  callerId: string,
  partnerId: string,
  options?: { ignoreCallId?: Types.ObjectId }
) {
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("_id verificationStatus videos isReal");
  if (!partner) throw new HttpError(404, "Partner not found");
  if (partner.verificationStatus !== "approved") throw new HttpError(403, "Partner is not available");

  if (await isBlocked(String(partner._id), callerId)) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(String(partner._id), callerId)) throw new HttpError(403, "Partner is not available");

  const caller = await User.findById(callerId).select("_id diamondBalance freeCallAvailable");
  if (!caller) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute();
  if (!hasCallAccess(caller, ratePerMinute)) {
    throw new HttpError(402, "Insufficient diamond balance to start a call");
  }

  const activeFilter: Record<string, unknown> = { callerId: caller._id, status: { $in: ACTIVE_CALL_STATUSES } };
  if (options?.ignoreCallId) {
    activeFilter._id = { $ne: options.ignoreCallId };
  }
  if (await CallLog.exists(activeFilter)) {
    throw new HttpError(409, "You are already in a call");
  }

  const videos = partner.videos ?? [];
  if (videos.length === 0) {
    throw new HttpError(404, "No video available for this partner");
  }

  const view = await PartnerVideoView.findOne({
    userId: caller._id,
    partnerId: partner._id,
  }).select("watchedUrls videosExhaustedAt updatedAt");
  const { watchedSet: watched } = await resolvePartnerArchiveState(view, partner);
  const unwatched = videos.filter((url) => !watched.has(url));
  if (unwatched.length === 0) {
    throw new HttpError(404, "No unwatched videos remaining");
  }

  const videoUrl = unwatched[0];
  const remainingVideos = unwatched.length - 1;
  return { partner, caller, videoUrl, remainingVideos, allVideosWatched: remainingVideos === 0, ratePerMinute };
}

/**
 * Starts a pending fake-partner ring with a persisted CallLog so cancellations and missed
 * ring timeouts appear in call history and chat, and upgrades seamlessly if connected.
 */
export async function startFakeRingCall(io: Server, callerId: string, partnerId: string) {
  const prep = await prepareCloudVideoCall(callerId, partnerId);
  const resolvedVideoUrl = toAbsoluteMediaUrl(prep.videoUrl) ?? prep.videoUrl;

  const call = await CallLog.create({
    callerId: prep.caller._id,
    partnerId: prep.partner._id,
    type: "video",
    status: "pending",
    initiatedBy: "user",
    isCloudVideo: true,
    videoUrl: resolvedVideoUrl,
    requestedAt: new Date(),
  });

  const callId = String(call._id);
  const callerUid = uidFromId(callerId);
  const callerToken = generateAgoraToken(callId, callerUid);

  const timer = setTimeout(async () => {
    fakeRingTimers.delete(callId);
    try {
      const missed = await CallLog.findOneAndUpdate(
        { _id: callId, status: "pending" },
        { $set: { status: "missed", endedAt: new Date() } },
        { new: true }
      );
      if (!missed) return;
      console.log(`Calls: fake partner ring ${callId} missed (timeout ${FAKE_RING_TIMEOUT_MS}ms)`);
      io.to(room("user", callerId)).emit("call:missed", { callId });
      await postCallOutcomeMessage(io, callerId, String(prep.partner._id), "missed", "user");
    } catch (err) {
      console.error(`FakePartnerCall: failed to mark ring ${callId} as missed`, err);
    }
  }, FAKE_RING_TIMEOUT_MS);
  fakeRingTimers.set(callId, timer);

  console.log(`Calls: fake partner ring ${callId} started (${FAKE_RING_TIMEOUT_MS}ms) for user ${callerId} → partner ${prep.partner._id}`);

  return {
    call,
    callId,
    channel: callId,
    token: callerToken,
    uid: callerUid,
    freeCallSeconds: prep.caller.freeCallAvailable ? FREE_FIRST_CALL_SECONDS : 0,
  };
}

/**
 * Starts a direct-video fallback call (used for non-real partners and fallback calls
 * when a real partner is unavailable). Upgrades an existing pending fake-ring CallLog if
 * present, otherwise creates a new ongoing CallLog, selects the next unwatched video,
 * creates an Agora channel/token for the user (without Agora Media Pull), and marks watched.
 */
export async function startCloudVideoCall(
  io: Server | undefined,
  callerId: string,
  partnerId: string,
  initiatedBy: CallInitiator = "user"
): Promise<CloudVideoCallResult> {
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const pendingRing = await CallLog.findOne({
    callerId,
    partnerId,
    status: "pending",
    isCloudVideo: true,
  }).sort({ requestedAt: -1 });

  if (pendingRing) {
    clearFakeRingTimer(String(pendingRing._id));
  }

  const { partner, caller, videoUrl, remainingVideos, allVideosWatched, ratePerMinute } = await prepareCloudVideoCall(
    callerId,
    partnerId,
    pendingRing ? { ignoreCallId: pendingRing._id } : undefined
  );

  const resolvedVideoUrl = toAbsoluteMediaUrl(videoUrl) ?? videoUrl;
  const now = new Date();

  let call = pendingRing
    ? await CallLog.findOneAndUpdate(
        { _id: pendingRing._id, status: "pending" },
        {
          $set: {
            status: "ongoing",
            initiatedBy,
            videoUrl: resolvedVideoUrl,
            acceptedAt: now,
          },
        },
        { new: true }
      )
    : null;

  if (!call) {
    call = await CallLog.create({
      callerId: caller._id,
      partnerId: partner._id,
      type: "video",
      status: "ongoing",
      initiatedBy,
      isCloudVideo: true,
      videoUrl: resolvedVideoUrl,
      requestedAt: now,
      acceptedAt: now,
    });
  }

  const channel = String(call._id);

  // Record this video as watched immediately so the next call advances instead of repeating.
  await recordPartnerVideoView(caller._id, partner._id, videoUrl, partner.videos ?? []);

  // Permanently archived (non-real) partners are also removed from favorites; real partners
  // stay in favorites and temporarily hide via getExcludedPartnerIds until their 4-5h unarchive.
  if (allVideosWatched && !partner.isReal) {
    await User.updateOne({ _id: caller._id }, { $pull: { favorites: partner._id } });
  }

  if (io) {
    await registerCallJoin(io, channel, "partner");
    // Safety cap if the client never emits call:joined; replaced by the exact 60s timer once joined.
    scheduleCloudVideoCap(io, channel, MAX_CLOUD_VIDEO_DURATION_MS + 15_000);
  }

  const uid = uidFromId(String(caller._id));
  const token = generateAgoraToken(channel, uid);
  const isFreeTrial = Boolean(caller.freeCallAvailable);
  const freeCallSeconds = isFreeTrial ? FREE_FIRST_CALL_SECONDS : 0;

  console.log(
    `FakePartnerCall: started direct-video callId=${channel} upgradedPending=${Boolean(pendingRing)} user=${caller._id} partner=${partner._id} remaining=${remainingVideos} freeTrial=${isFreeTrial} videoUrl=${resolvedVideoUrl}`
  );

  return {
    call,
    callId: channel,
    channel,
    token,
    uid,
    publisherUid: PUBLISHER_UID,
    videoUrl: resolvedVideoUrl,
    isDirectVideo: true,
    isFreeTrial,
    freeCallSeconds,
    diamondBalance: caller.diamondBalance,
    showTimer: caller.diamondBalance <= HIDE_TIMER_DIAMONDS_THRESHOLD,
    lowDiamondThreshold: ratePerMinute,
    allVideosWatched,
    remainingVideos,
  };
}

/**
 * Records a declined or missed call outcome (used when a client-simulated incoming/fake call
 * ends without being accepted/connected) so CallLog history, Admin calls, and chat stay in sync.
 */
export async function recordCallOutcome(
  io: Server | undefined,
  callerId: string,
  partnerId: string,
  status: "declined" | "missed",
  initiatedBy: CallInitiator = "partner",
  callId?: string
): Promise<{ call: ICallLog; duplicate: boolean }> {
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");
  const partner = await Partner.findById(partnerId).select("_id");
  if (!partner) throw new HttpError(404, "Partner not found");

  if (callId !== undefined) {
    if (!Types.ObjectId.isValid(callId)) throw new HttpError(400, "Valid callId is required");
    clearFakeRingTimer(callId);

    const existing = await CallLog.findOne({ _id: callId, callerId, partnerId });
    if (existing) {
      if (existing.status !== "pending") {
        return { call: existing, duplicate: true };
      }
      existing.status = status;
      existing.endedAt = new Date();
      await existing.save();
      if (io) {
        await postCallOutcomeMessage(io, callerId, partnerId, status, existing.initiatedBy);
      }
      return { call: existing, duplicate: false };
    }
  }

  const now = new Date();
  const call = await CallLog.create({
    callerId: new Types.ObjectId(callerId),
    partnerId: partner._id,
    type: "video",
    status,
    initiatedBy,
    isCloudVideo: true,
    requestedAt: now,
    endedAt: now,
  });

  if (io) {
    await postCallOutcomeMessage(io, callerId, partnerId, status, initiatedBy);
  }

  return { call, duplicate: false };
}

/**
 * Stops the cloud player for a call. Idempotent and safe to call even if no session exists.
 * Does NOT throw.
 */
export async function stopFakePartnerCall(callId: string): Promise<void> {
  try {
    await stopPublisher(callId);
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`FakePartnerCall: stopFakePartnerCall error for callId=${callId}: ${msg}`);
  }
}

/**
 * Called from server.ts startup chain, after endAllOngoingCallsOnStartup.
 * Stops any dangling cloud players that may still be running from before the restart.
 * Does NOT throw.
 */
export async function stopAllFakePartnerCalls(): Promise<void> {
  try {
    await stopAllPublishers();
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`FakePartnerCall: stopAllFakePartnerCalls error: ${msg}`);
  }
}
