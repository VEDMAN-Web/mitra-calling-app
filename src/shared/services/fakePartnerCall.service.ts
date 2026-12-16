import { Server } from "socket.io";
import { Types } from "mongoose";
import { ICallLog } from "../../models/CallLog";
import { IPartner } from "../../models/Partner";
import { PartnerVideoView } from "../../models/PartnerVideoView";
import { registerCallJoin } from "./call.service";
import { startPublisher, stopPublisher, stopAllPublishers } from "./agoraPublisher.service";

/**
 * Called from calls.socket.ts immediately after the CallLog is created as ongoing.
 * 1. Fetches the next unwatched video URL for this caller from partner.videos[].
 * 2. Calls registerCallJoin(io, callId, "partner") so billing starts when Flutter user joins.
 * 3. Calls startPublisher(callId, channel, videoUrl) non-blocking.
 * Does NOT throw — all errors are caught internally.
 */
export async function startFakePartnerCall(
  io: Server,
  call: ICallLog,
  caller: { _id: Types.ObjectId },
  partner: IPartner
): Promise<void> {
  try {
    // 1. Find next unwatched video URL using local logic (do not call the HTTP endpoint)
    const view = await PartnerVideoView.findOne({
      userId: String(caller._id),
      partnerId: String(partner._id),
    }).select("watchedUrls");
    const watched = new Set(view?.watchedUrls ?? []);
    const videoUrl =
      (partner.videos ?? []).find((url) => !watched.has(url)) ??
      (partner.videos?.[0] ?? null);

    // 2. Register partner side join so billing starts when Flutter user sends call:joined
    await registerCallJoin(io, String(call._id), "partner");

    // 3. Start cloud player (non-blocking — publisher failure must NOT crash billing)
    if (videoUrl) {
      const channel = String(call._id);
      void startPublisher(String(call._id), channel, videoUrl).then((session) => {
        if (!session)
          console.error(`AgoraPublisher: failed to start for call ${call._id}`);
      });
    } else {
      console.warn(
        `FakePartnerCall: partner ${partner._id} has no videos — call ${call._id} will have no video stream`
      );
    }
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`FakePartnerCall: startFakePartnerCall error for call ${call._id}: ${msg}`);
  }
}

/**
 * Called when the user ends a fake partner call (from call:end handler).
 * Stops the cloud player; does NOT touch billing (endOngoingCall handles that).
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
