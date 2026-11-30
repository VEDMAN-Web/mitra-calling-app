import { Request, Response } from "express";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { goOnline, goOffline } from "../../shared/services/presence.service";

export async function setAvailability(req: Request, res: Response) {
  const { isOnline } = req.body as { isOnline?: boolean };
  if (typeof isOnline !== "boolean") throw new HttpError(400, "isOnline must be a boolean");

  const partner = await Partner.findById(req.actor!.id);
  if (!partner) throw new HttpError(404, "Partner not found");
  if (isOnline && partner.verificationStatus !== "approved") {
    throw new HttpError(403, "Partner is not approved yet");
  }

  if (isOnline) {
    await goOnline(String(partner._id));
  } else {
    await goOffline(String(partner._id));
  }

  res.json({ isOnline });
}
