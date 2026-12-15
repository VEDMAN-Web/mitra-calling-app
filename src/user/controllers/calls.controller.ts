import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { User } from "../../models/User";
import { HttpError } from "../../common/utils/HttpError";
import { getRatePerMinute } from "../../shared/services/callRate.service";
import { generateAgoraToken, uidFromId } from "../../common/utils/agora";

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

  const partner = await Partner.findById(partnerId).select("_id");
  if (!partner) throw new HttpError(404, "Partner not found");

  // Generate a unique channel name and uid for the caller
  const channelName = `bg_${req.userId}_${Date.now()}`;
  const uid = uidFromId(req.userId!);
  const token = generateAgoraToken(channelName, uid);

  res.json({ channel: channelName, token, uid });
}

// Disabled: diamonds are now deducted automatically on the backend, once per minute, as soon as
// both the user and the partner have joined the Agora call (see call.service.ts: registerCallJoin /
// billCallMinute). Kept as a no-op so older clients that still call this don't get double-charged.
export async function deductCallDiamonds(req: Request, res: Response) {
  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  res.json({ diamondsCharged: 0, diamondBalance: user.diamondBalance });
}
