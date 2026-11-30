import { Request, Response } from "express";
import { Types } from "mongoose";
import { Notification } from "../../models/Notification";
import { HttpError } from "../../common/utils/HttpError";
import { toNotificationItem } from "../../shared/services/notification.service";

export async function listNotifications(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(50, Number(req.query.limit) || 20);

  const [unreadCount, records] = await Promise.all([
    Notification.countDocuments({ partnerId, readAt: { $exists: false } }),
    Notification.find({ partnerId })
      .sort({ createdAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
  ]);

  res.json({ page, limit, unreadCount, notifications: records.map(toNotificationItem) });
}

export async function markNotificationsRead(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const { ids } = (req.body ?? {}) as { ids?: unknown };
  const now = new Date();

  let filter: Record<string, unknown> = { partnerId, readAt: { $exists: false } };
  if (ids !== undefined) {
    if (!Array.isArray(ids) || ids.some((id) => typeof id !== "string" || !Types.ObjectId.isValid(id))) {
      throw new HttpError(400, "ids must be an array of notification ids");
    }
    filter = { ...filter, _id: { $in: ids } };
  }

  await Notification.updateMany(filter, { $set: { readAt: now } });
  const unreadCount = await Notification.countDocuments({ partnerId, readAt: { $exists: false } });
  res.json({ unreadCount });
}
