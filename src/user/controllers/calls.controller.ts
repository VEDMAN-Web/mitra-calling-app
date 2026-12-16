import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { User } from "../../models/User";
import { PartnerVideoView } from "../../models/PartnerVideoView";
import { CallLog } from "../../models/CallLog";
import { HttpError } from "../../common/utils/HttpError";
import { getRatePerMinute } from "../../shared/services/callRate.service";
import { generateAgoraToken, uidFromId, PUBLISHER_UID } from "../../common/utils/agora";
import { startPublisher, stopPublisher } from "../../shared/services/agoraPublisher.service";
import { registerCallJoin } from "../../shared/services/call.service";
import { endOngoingCall } from "../../shared/services/call.service";

export async function checkCallEligibility(req: Request, res: Response) {
  const { partnerId } = req.body as { partnerId?: string };
  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("_id");
  if (!partner) throw new HttpError(404, "Partner not found");

  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute();

  res.json({
    hasEnoughDiamonds: user.diamondBalance >= ratePerMinute,
  });
}

export async function getAgoraToken(req: Request, res: Response) {
  const { partnerId } = req.body as { partnerId?: string };
  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("_id videos");
  if (!partner) throw new HttpError(404, "Partner not found");

  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  // Check diamond balance
  const ratePerMinute = await getRatePerMinute();
  if (user.diamondBalance < ratePerMinute) throw new HttpError(402, "Insufficient diamond balance");

  // Create CallLog as ongoing — required for billing and call history
  const call = await CallLog.create({
    callerId: user._id,
    partnerId: partner._id,
    type: "video",
    status: "ongoing",
    initiatedBy: "user",
    requestedAt: new Date(),
    acceptedAt: new Date(),
  });

  const channelName = String(call._id);
  const uid = uidFromId(req.userId!);
  const token = generateAgoraToken(channelName, uid);

  // Register partner side join so billing starts when Flutter sends call:joined
  const io = req.app.get("io");
  if (io) {
    void registerCallJoin(io, String(call._id), "partner");
  }

  // Start publisher — find next unwatched video
  const videos = partner.videos ?? [];
  if (videos.length > 0) {
    const view = await PartnerVideoView.findOne({
      userId: req.userId,
      partnerId: partner._id,
    }).select("watchedUrls");
    const watched = new Set(view?.watchedUrls ?? []);
    const videoUrl = videos.find((url) => !watched.has(url)) ?? videos[0];

    void startPublisher(String(call._id), channelName, videoUrl).then((session) => {
      if (session) {
        console.log(`AgoraToken: publisher started callId=${call._id}`);
      } else {
        console.error(`AgoraToken: publisher failed callId=${call._id}`);
      }
    });
  } else {
    console.warn(`AgoraToken: partner ${partnerId} has no videos`);
  }

  res.json({ channel: channelName, token, uid, publisherUid: PUBLISHER_UID, callId: String(call._id) });
}

export async function stopAgoraPublisher(req: Request, res: Response) {
  const { callId } = req.body as { callId?: string };
  if (!callId || !Types.ObjectId.isValid(callId)) throw new HttpError(400, "callId is required");

  const io = req.app.get("io");
  if (io) {
    await endOngoingCall(io, callId, "hangup");
  }
  await stopPublisher(callId);
  res.json({ ok: true });
}

// Disabled: diamonds are now deducted automatically on the backend, once per minute, as soon as
// both the user and the partner have joined the Agora call (see call.service.ts: registerCallJoin /
// billCallMinute). Kept as a no-op so older clients that still call this don't get double-charged.
export async function deductCallDiamonds(req: Request, res: Response) {
  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  res.json({ diamondsCharged: 0, diamondBalance: user.diamondBalance });
}
