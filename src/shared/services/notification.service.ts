import { Notification, NotificationType, INotification } from "../../models/Notification";
import { emitToActor } from "../../sockets/chat.socket";
import { sendPushToPartner, sendPushToUser } from "../../common/utils/onesignal";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { isBlocked, isBlockedByUser } from "./block.service";
import { toAbsoluteMediaUrl } from "../../common/utils/storage";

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

// Android channel and sound files the user app has set up for chat messages (they must exist inside the app).
// If the app developer changes the channel id (for example to ..._v3), change it here too.
const USER_APP_CHAT_PUSH = {
  androidChannelId: "partner_messages_v2",
  androidSound: "message_tone",
  iosSound: "message_tone.wav",
};

// Push for a new chat message, sent to the other side of the conversation (user -> partner or partner -> user).
// It is sent whether or not the receiver has a socket open: the message also goes out live over the socket, and the
// app hides the push while that chat is on screen. It is never sent when the receiver is blocked.
// `preview` is the message text, or "📷 Photo" for an image. `data.avatarUrl` is the sender's picture.
// Never throws: it is called fire-and-forget, and an unhandled rejection would stop the server.
export async function pushNewChatMessage(
  userId: string,
  partnerId: string,
  conversationId: string,
  senderRole: "user" | "partner",
  preview: string,
  messageId: string
): Promise<void> {
  try {
    const toPartner = senderRole === "user";
    if (toPartner ? await isBlocked(partnerId, userId) : await isBlockedByUser(partnerId, userId)) return;

    const sender = toPartner
      ? await User.findById(userId).select("name avatarUrl imageUrl")
      : await Partner.findById(partnerId).select("name avatarUrl");
    const avatarUrl = toAbsoluteMediaUrl(sender?.avatarUrl || (toPartner ? (sender as { imageUrl?: string } | null)?.imageUrl : undefined));
    const payload = {
      title: sender?.name ?? "New message",
      body: preview.slice(0, 80),
      data: { type: "message", conversationId, messageId, ...(avatarUrl ? { avatarUrl } : {}) },
      highPriority: true,
    };
    if (toPartner) await sendPushToPartner(partnerId, payload);
    else await sendPushToUser(userId, { ...payload, ...USER_APP_CHAT_PUSH });
  } catch (err) {
    console.error(`Notifications: failed to push new chat message in conversation ${conversationId}`, err);
  }
}
