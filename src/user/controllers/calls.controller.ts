import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { HttpError } from "../../common/utils/HttpError";
import { getRatePerMinute } from "../../shared/services/callRate.service";

export async function checkCallEligibility(req: Request, res: Response) {
  const { partnerId } = req.body as { partnerId?: string };
  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");

  const partner = await Partner.findById(partnerId).select("isVip");
  if (!partner) throw new HttpError(404, "Partner not found");

  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute(partner.isVip);

  res.json({
    isVip: partner.isVip,
    hasEnoughDiamonds: user.diamondBalance >= ratePerMinute,
  });
}

export async function deductCallDiamonds(req: Request, res: Response) {
  const { partnerId, durationSeconds } = req.body as { partnerId?: string; durationSeconds?: number };
  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");
  if (typeof durationSeconds !== "number" || durationSeconds <= 0) {
    throw new HttpError(400, "durationSeconds must be a positive number");
  }

  const partner = await Partner.findById(partnerId).select("isVip");
  if (!partner) throw new HttpError(404, "Partner not found");

  const user = await User.findById(req.userId);
  if (!user) throw new HttpError(404, "User not found");

  const ratePerMinute = await getRatePerMinute(partner.isVip);
  const fullCost = Math.round((ratePerMinute * durationSeconds) / 60);
  const diamondsCharged = Math.min(fullCost, user.diamondBalance);

  user.diamondBalance -= diamondsCharged;
  await user.save();

  await Transaction.create({
    userId: user._id,
    type: "call_deduction",
    amount: -diamondsCharged,
    balanceAfter: user.diamondBalance,
    meta: { partnerId: partner._id, durationSeconds, ratePerMinute },
  });

  res.json({ diamondsCharged, diamondBalance: user.diamondBalance });
}
