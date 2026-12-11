import { Request, Response } from "express";
import { Types } from "mongoose";
import { CallLog, CallStatus } from "../../models/CallLog";
import { HttpError } from "../../common/utils/HttpError";
import { toAbsoluteMediaUrl } from "../../common/utils/cloudinary";

type PopulatedParty = { _id: Types.ObjectId; name?: string; phone?: string; avatarUrl?: string } | null;

const CALL_STATUSES: CallStatus[] = ["pending", "ongoing", "declined", "completed", "missed"];

export async function listCallHistory(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const { userId, partnerId, status } = req.query as Record<string, string | undefined>;

  const filter: Record<string, unknown> = {};
  if (userId) {
    if (!Types.ObjectId.isValid(userId)) throw new HttpError(400, "Invalid userId");
    filter.callerId = userId;
  }
  if (partnerId) {
    if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partnerId");
    filter.partnerId = partnerId;
  }
  if (status !== undefined) {
    if (!CALL_STATUSES.includes(status as CallStatus)) {
      throw new HttpError(400, `status must be one of ${CALL_STATUSES.join(", ")}`);
    }
    filter.status = status;
  }

  const [calls, total] = await Promise.all([
    CallLog.find(filter)
      .sort({ requestedAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit)
      .populate("callerId", "name phone avatarUrl")
      .populate("partnerId", "name phone avatarUrl"),
    CallLog.countDocuments(filter),
  ]);

  res.json({
    page,
    limit,
    total,
    calls: calls.map((c) => {
      const user = c.callerId as unknown as PopulatedParty;
      const partner = c.partnerId as unknown as PopulatedParty;
      return {
        id: c._id,
        user: user ? { id: user._id, name: user.name ?? null, phone: user.phone ?? null, avatarUrl: toAbsoluteMediaUrl(user.avatarUrl) } : null,
        partner: partner
          ? { id: partner._id, name: partner.name ?? null, phone: partner.phone ?? null, avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) }
          : null,
        type: c.type,
        status: c.status,
        initiatedBy: c.initiatedBy,
        requestedAt: c.requestedAt,
        acceptedAt: c.acceptedAt ?? null,
        endedAt: c.endedAt ?? null,
        durationSeconds: c.durationSeconds ?? null,
        diamondsCharged: c.diamondsCharged,
      };
    }),
  });
}
