import { Request, Response } from "express";
import { CallLog, CallStatus } from "../../models/CallLog";
import { HttpError } from "../../common/utils/HttpError";
import { blockedPartnerIdsOf } from "../services/block.service";

const CALL_STATUSES: CallStatus[] = ["pending", "ongoing", "declined", "completed", "missed"];

export async function listCallHistory(req: Request, res: Response) {
  const actor = req.actor!;
  const ownerFilter =
    actor.role === "user"
      ? { callerId: actor.id }
      : { partnerId: actor.id, isCloudVideo: { $ne: true } };

  const status = req.query.status;
  if (status !== undefined && !CALL_STATUSES.includes(status as CallStatus)) {
    throw new HttpError(400, `status must be one of ${CALL_STATUSES.join(", ")}`);
  }
  const filter = status ? { ...ownerFilter, status: status as CallStatus } : ownerFilter;

  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);

  const calls = await CallLog.find(filter)
    .sort({ requestedAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  if (actor.role !== "user") {
    res.json({ page, limit, calls });
    return;
  }
  const blockedIds = new Set((await blockedPartnerIdsOf(actor.id)).map(String));
  res.json({
    page,
    limit,
    calls: calls.map((c) => ({ ...c.toObject(), isBlocked: blockedIds.has(String(c.partnerId)) })),
  });
}
