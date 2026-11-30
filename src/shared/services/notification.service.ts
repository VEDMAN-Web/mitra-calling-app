import { Notification, NotificationType, INotification } from "../../models/Notification";
import { emitToActor } from "../../sockets/chat.socket";
import { isConnected } from "../../sockets/connections";
import { sendPushToPartner } from "../../common/utils/onesignal";
import { User } from "../../models/User";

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
    void sendPushToPartner(partnerId, { title, body, data, highPriority: false });
  } catch (err) {
    console.error(`Notifications: failed to notify partner ${partnerId} (${type})`, err);
  }
}

// Push for a new chat message, only when the partner has no open socket to receive it live.
// Never throws: it is called fire-and-forget, and an unhandled rejection would stop the server.
export async function pushNewMessageIfPartnerOffline(
  partnerId: string,
  userId: string,
  conversationId: string,
  text: string
): Promise<void> {
  try {
    if (isConnected("partner", partnerId)) return;
    const user = await User.findById(userId).select("name");
    await sendPushToPartner(partnerId, {
      title: user?.name ?? "New message",
      body: text.slice(0, 80),
      data: { type: "message", conversationId },
    });
  } catch (err) {
    console.error(`Notifications: failed to push new message to partner ${partnerId}`, err);
  }
}
