import { Request, Response } from "express";
import { UploadLimit } from "../../models/UploadLimit";
import { HttpError } from "../../common/utils/HttpError";
import { getUploadLimits, MAX_UPLOAD_LIMIT_MB, MIN_UPLOAD_LIMIT_MB, UPLOAD_LIMIT_KEYS } from "../services/uploadLimits.service";

export async function getLimits(_req: Request, res: Response) {
  res.json({ uploadLimits: await getUploadLimits() });
}

export async function updateLimits(req: Request, res: Response) {
  const body = (req.body ?? {}) as Record<string, unknown>;
  const $set: Record<string, number> = {};

  for (const key of UPLOAD_LIMIT_KEYS) {
    const value = body[key];
    if (value === undefined) continue;
    if (typeof value !== "number" || !(value >= MIN_UPLOAD_LIMIT_MB && value <= MAX_UPLOAD_LIMIT_MB)) {
      throw new HttpError(400, `${key} must be a number between ${MIN_UPLOAD_LIMIT_MB} and ${MAX_UPLOAD_LIMIT_MB}`);
    }
    $set[key] = value;
  }

  if (Object.keys($set).length === 0) throw new HttpError(400, "Provide at least one limit to update");

  await UploadLimit.findOneAndUpdate({}, { $set }, { upsert: true });

  res.json({ uploadLimits: await getUploadLimits() });
}
