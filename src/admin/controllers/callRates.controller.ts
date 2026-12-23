import { Request, Response } from "express";
import { CallRate } from "../../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL } from "../../config/diamondPackages";
import { getCallRates, MAX_CHAT_IMAGE_MAX_MB } from "../../shared/services/callRate.service";
import { HttpError } from "../../common/utils/HttpError";

function parseNonNegativeNumber(value: unknown, field: string): number | undefined {
  if (value === undefined) return undefined;
  if (typeof value !== "number" || !Number.isFinite(value) || value < 0) {
    throw new HttpError(400, `${field} must be a non-negative number`);
  }
  return value;
}

export async function getRates(_req: Request, res: Response) {
  res.json({ callRates: await getCallRates() });
}

export async function updateRates(req: Request, res: Response) {
  const body = (req.body ?? {}) as {
    ratePerMinute?: unknown;
    partnerInrPerCallDiamond?: unknown;
    partnerInrPerGiftDiamond?: unknown;
    realPartnerUnarchiveHours?: unknown;
    chatImageMaxMb?: unknown;
  };

  const ratePerMinute = parseNonNegativeNumber(body.ratePerMinute, "ratePerMinute");
  const partnerInrPerCallDiamond = parseNonNegativeNumber(
    body.partnerInrPerCallDiamond,
    "partnerInrPerCallDiamond"
  );
  const partnerInrPerGiftDiamond = parseNonNegativeNumber(
    body.partnerInrPerGiftDiamond,
    "partnerInrPerGiftDiamond"
  );
  const realPartnerUnarchiveHours = parseNonNegativeNumber(
    body.realPartnerUnarchiveHours,
    "realPartnerUnarchiveHours"
  );
  const chatImageMaxMb = parseNonNegativeNumber(body.chatImageMaxMb, "chatImageMaxMb");
  if (chatImageMaxMb !== undefined && (chatImageMaxMb <= 0 || chatImageMaxMb > MAX_CHAT_IMAGE_MAX_MB)) {
    throw new HttpError(400, `chatImageMaxMb must be between 0.1 and ${MAX_CHAT_IMAGE_MAX_MB}`);
  }

  const $set: Record<string, number> = {};
  if (ratePerMinute !== undefined) $set.ratePerMinute = ratePerMinute;
  if (partnerInrPerCallDiamond !== undefined) $set.partnerInrPerCallDiamond = partnerInrPerCallDiamond;
  if (partnerInrPerGiftDiamond !== undefined) $set.partnerInrPerGiftDiamond = partnerInrPerGiftDiamond;
  if (realPartnerUnarchiveHours !== undefined) $set.realPartnerUnarchiveHours = realPartnerUnarchiveHours;
  if (chatImageMaxMb !== undefined) $set.chatImageMaxMb = chatImageMaxMb;

  if (Object.keys($set).length === 0) {
    throw new HttpError(400, "Provide at least one setting to update");
  }

  const updateOp: Record<string, unknown> = { $set };
  if (ratePerMinute === undefined) {
    updateOp.$setOnInsert = { ratePerMinute: DIAMONDS_PER_MINUTE_CALL };
  }

  await CallRate.findOneAndUpdate({}, updateOp, { new: true, upsert: true });

  res.json({ callRates: await getCallRates() });
}
