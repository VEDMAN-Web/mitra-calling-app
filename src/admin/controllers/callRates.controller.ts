import { Request, Response } from "express";
import { CallRate } from "../../models/CallRate";
import { getCallRates } from "../../shared/services/callRate.service";
import { HttpError } from "../../common/utils/HttpError";

export async function getRates(_req: Request, res: Response) {
  res.json({ callRates: await getCallRates() });
}

export async function updateRates(req: Request, res: Response) {
  const { ratePerMinute } = req.body as { ratePerMinute?: number };

  if (ratePerMinute === undefined) {
    throw new HttpError(400, "ratePerMinute is required");
  }
  if (typeof ratePerMinute !== "number" || ratePerMinute < 0) {
    throw new HttpError(400, "ratePerMinute must be a non-negative number");
  }

  const rate = await CallRate.findOneAndUpdate(
    {},
    { $set: { ratePerMinute } },
    { new: true, upsert: true }
  );

  res.json({ callRates: rate });
}
