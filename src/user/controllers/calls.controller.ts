import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { User } from "../../models/User";
import { CallLog } from "../../models/CallLog";
import { HttpError } from "../../common/utils/HttpError";
import { getRatePerMinute } from "../../shared/services/callRate.service";
import { stopPublisher } from "../../shared/services/agoraPublisher.service";
import { endOngoingCall, FREE_FIRST_CALL_SECONDS, hasCallAccess } from "../../shared/services/call.service";
import { recordCallOutcome, startCloudVideoCall } from "../../shared/services/fakePartnerCall.service";
import { getEffectiveFreeCallAvailable } from "../../shared/services/deviceFreeTrial.service";

export async function checkCallEligibility(req: Request, res: Response) {
  const { partnerId } = req.body as { partnerId?: string };
  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("_id");
  if (!partner) throw new HttpError(404, "Partner not found");

  const user = await User.findById(req.userId).select("diamondBalance freeCallAvailable deviceId lastDeviceId");
  if (!user) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute();
  const freeCallAvailable = await getEffectiveFreeCallAvailable(user);

  res.json({
    hasEnoughDiamonds: hasCallAccess({ diamondBalance: user.diamondBalance, freeCallAvailable }, ratePerMinute),
    freeCallAvailable,
    freeCallSeconds: freeCallAvailable ? FREE_FIRST_CALL_SECONDS : 0,
  });
}

export async function getAgoraToken(req: Request, res: Response) {
  const { partnerId, initiatedBy } = req.body as { partnerId?: string; initiatedBy?: string };
  if (initiatedBy !== undefined && initiatedBy !== "user" && initiatedBy !== "partner") {
    throw new HttpError(400, "initiatedBy must be 'user' or 'partner'");
  }
  console.log(`AgoraToken: request from user ${req.userId} for partner ${partnerId} initiatedBy=${initiatedBy ?? "user"}`);
  const result = await startCloudVideoCall(
    req.app.get("io"),
    req.userId!,
    partnerId || "",
    initiatedBy
  );

  res.json({
    channel: result.channel,
    token: result.token,
    uid: result.uid,
    publisherUid: result.publisherUid,
    videoUrl: result.videoUrl,
    isDirectVideo: result.isDirectVideo,
    isFreeTrial: result.isFreeTrial,
    freeCallSeconds: result.freeCallSeconds,
    diamondBalance: result.diamondBalance,
    showTimer: result.showTimer,
    lowDiamondThreshold: result.lowDiamondThreshold,
    callId: result.callId,
    allVideosWatched: result.allVideosWatched,
    remainingVideos: result.remainingVideos,
  });
}

export async function stopAgoraPublisher(req: Request, res: Response) {
  const id = String(req.body?.callId || req.body?.channel || "").trim();
  if (!id || !Types.ObjectId.isValid(id)) throw new HttpError(400, "Valid callId is required");

  const call = await CallLog.findById(id).select("callerId");
  if (!call) throw new HttpError(404, "Call not found");
  if (String(call.callerId) !== req.userId) throw new HttpError(403, "Not a participant of this call");

  const io = req.app.get("io");
  if (io) {
    await endOngoingCall(io, id, "hangup");
  }
  await stopPublisher(id);
  res.json({ ok: true });
}

export async function logCallOutcome(req: Request, res: Response) {
  const { partnerId, status, initiatedBy, callId } = req.body as {
    partnerId?: string;
    status?: string;
    initiatedBy?: string;
    callId?: string;
  };
  if (status !== "declined" && status !== "missed") {
    throw new HttpError(400, "status must be 'declined' or 'missed'");
  }
  if (initiatedBy !== undefined && initiatedBy !== "user" && initiatedBy !== "partner") {
    throw new HttpError(400, "initiatedBy must be 'user' or 'partner'");
  }

  const result = await recordCallOutcome(
    req.app.get("io"),
    req.userId!,
    partnerId || "",
    status,
    initiatedBy ?? "partner",
    callId
  );

  res.status(result.duplicate ? 200 : 201).json({ call: result.call });
}

// Disabled: diamonds are now deducted automatically on the backend, once per minute, as soon as
// both the user and the partner have joined the Agora call (see call.service.ts: registerCallJoin /
// billCallChunk). Kept as a no-op so older clients that still call this don't get double-charged.
export async function deductCallDiamonds(req: Request, res: Response) {
  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  res.json({ diamondsCharged: 0, diamondBalance: user.diamondBalance });
}
