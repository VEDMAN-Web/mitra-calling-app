import { Request, Response } from "express";
import { CallRate } from "../../models/CallRate";
import { getCallRates } from "../../shared/services/callRate.service";
import { HttpError } from "../../common/utils/HttpError";

export async function getRates(_req: Request, res: Response) {
  res.json({ callRates: await getCallRates() });
}

export async function updateRates(req: Request, res: Response) {
  const { vipRatePerMinute, normalRatePerMinute } = req.body as {
    vipRatePerMinute?: number;
    normalRatePerMinute?: number;
  };

  if (vipRatePerMinute === undefined && normalRatePerMinute === undefined) {
    throw new HttpError(400, "vipRatePerMinute or normalRatePerMinute is required");
  }
  if (vipRatePerMinute !== undefined && (typeof vipRatePerMinute !== "number" || vipRatePerMinute < 0)) {
    throw new HttpError(400, "vipRatePerMinute must be a non-negative number");
  }
  if (normalRatePerMinute !== undefined && (typeof normalRatePerMinute !== "number" || normalRatePerMinute < 0)) {
    throw new HttpError(400, "normalRatePerMinute must be a non-negative number");
  }

  const current = await getCallRates();
  const rate = await CallRate.findOneAndUpdate(
    {},
    {
      $set: {
        vipRatePerMinute: vipRatePerMinute ?? current.vipRatePerMinute,
        normalRatePerMinute: normalRatePerMinute ?? current.normalRatePerMinute,
      },
    },
    { new: true, upsert: true }
  );

  res.json({ callRates: rate });
}
