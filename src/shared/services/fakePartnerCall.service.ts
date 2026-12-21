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
import { MAX_CLOUD_VIDEO_DURATION_MS } from "../../config/presence";
import { registerCallJoin, scheduleCloudVideoCap } from "./call.service";
import { stopPublisher, stopAllPublishers } from "./agoraPublisher.service";
import { toAbsoluteMediaUrl } from "../../common/utils/cloudinary";

const ACTIVE_CALL_STATUSES: CallStatus[] = ["pending", "ongoing"];

export interface CloudVideoCallResult {
  call: ICallLog;
  callId: string;
  channel: string;
  token: string;
  uid: number;
  publisherUid: number;
  videoUrl: string;
  isDirectVideo: boolean;
  allVideosWatched: boolean;
  remainingVideos: number;
}

/**
 * Validates whether a user can start a cloud-video call with this partner and returns the next
 * unwatched video URL along with how many unwatched videos will remain afterward.
 */
export async function prepareCloudVideoCall(callerId: string, partnerId: string) {
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("_id verificationStatus videos");
  if (!partner) throw new HttpError(404, "Partner not found");
  if (partner.verificationStatus !== "approved") throw new HttpError(403, "Partner is not available");

  if (await isBlocked(String(partner._id), callerId)) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(String(partner._id), callerId)) throw new HttpError(403, "Partner is not available");

  const caller = await User.findById(callerId).select("_id diamondBalance");
  if (!caller) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute();
  if (caller.diamondBalance < ratePerMinute) {
    throw new HttpError(402, "Insufficient diamond balance to start a call");
  }

  if (await CallLog.exists({ callerId: caller._id, status: { $in: ACTIVE_CALL_STATUSES } })) {
    throw new HttpError(409, "You are already in a call");
  }

  const videos = partner.videos ?? [];
  if (videos.length === 0) {
    throw new HttpError(404, "No video available for this partner");
  }

  const view = await PartnerVideoView.findOne({
    userId: caller._id,
    partnerId: partner._id,
  }).select("watchedUrls");
  const watched = new Set(view?.watchedUrls ?? []);
  const unwatched = videos.filter((url) => !watched.has(url));
  if (unwatched.length === 0) {
    throw new HttpError(404, "No unwatched videos remaining");
  }

  const videoUrl = unwatched[0];
  const remainingVideos = unwatched.length - 1;
  return { partner, caller, videoUrl, remainingVideos, allVideosWatched: remainingVideos === 0 };
}

/**
 * Starts a direct-video fallback call (used for non-real partners and fallback calls
 * when a real partner is unavailable). Validates eligibility, selects the next unwatched
 * video, creates an Agora channel/token for the user (without invoking Agora Media Pull),
 * returns the videoUrl for client-side overlay playback, and marks the video as watched.
 */
export async function startCloudVideoCall(
  io: Server | undefined,
  callerId: string,
  partnerId: string,
  initiatedBy: CallInitiator = "user"
): Promise<CloudVideoCallResult> {
  const { partner, caller, videoUrl, remainingVideos, allVideosWatched } = await prepareCloudVideoCall(
    callerId,
    partnerId
  );

  const resolvedVideoUrl = toAbsoluteMediaUrl(videoUrl) ?? videoUrl;

  const call = await CallLog.create({
    callerId: caller._id,
    partnerId: partner._id,
    type: "video",
    status: "ongoing",
    initiatedBy,
    isCloudVideo: true,
    videoUrl: resolvedVideoUrl,
    requestedAt: new Date(),
    acceptedAt: new Date(),
  });

  const channel = String(call._id);

  // Record this video as watched immediately so the next call advances instead of repeating.
  await PartnerVideoView.updateOne(
    { userId: caller._id, partnerId: partner._id },
    { $addToSet: { watchedUrls: videoUrl } },
    { upsert: true }
  );

  // If all of this partner's videos are now watched, remove her from the user's favorites too.
  if (allVideosWatched) {
    await User.updateOne({ _id: caller._id }, { $pull: { favorites: partner._id } });
  }

  if (io) {
    await registerCallJoin(io, channel, "partner");
    // Safety cap if the client never emits call:joined; replaced by the exact 60s timer once joined.
    scheduleCloudVideoCap(io, channel, MAX_CLOUD_VIDEO_DURATION_MS + 15_000);
  }

  const uid = uidFromId(String(caller._id));
  const token = generateAgoraToken(channel, uid);

  console.log(
    `FakePartnerCall: started direct-video callId=${channel} user=${caller._id} partner=${partner._id} remaining=${remainingVideos}`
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
    allVideosWatched,
    remainingVideos,
  };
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
