import { Notification, NotificationType, INotification } from "../../models/Notification";
import { emitToActor } from "../../sockets/chat.socket";

export function toNotificationItem(record: INotification) {
  return {
    id: String(record._id),
    type: record.type,
    title: record.title,
    body: record.body,
    data: record.data ?? {},
    readAt: record.readAt ?? null,
    createdAt: record.createdAt,
  };
}

// Stores a notification for a partner and pushes it live. Never throws: a notification failure must not break the action that caused it.
export async function notifyPartner(
  partnerId: string,
  type: NotificationType,
  title: string,
  body: string,
  data: Record<string, unknown> = {}
): Promise<void> {
  try {
    const record = await Notification.create({ partnerId, type, title, body, data });
    emitToActor("partner", partnerId, "notification:new", toNotificationItem(record));
  } catch (err) {
    console.error(`Notifications: failed to notify partner ${partnerId} (${type})`, err);
  }
}
