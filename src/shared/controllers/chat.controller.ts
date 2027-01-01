import { Request, Response } from "express";
import { Types } from "mongoose";
import { Conversation } from "../../models/Conversation";
import { Message, IMessage } from "../../models/Message";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import {
  assertParticipant,
  getOrCreateConversation,
  postCallLogMessage,
  postMessageAs,
  postImageMessage,
} from "../services/chat.service";
import { blockedPartnerIdsOf, blockedUserIdsOf, isBlockedByUser } from "../services/block.service";
import { broadcastNewMessage } from "../../sockets/chat.socket";
import { pushNewChatMessage } from "../services/notification.service";
import { uploadedChatImageUrl, deleteChatImage, toAbsoluteMediaUrl } from "../../config/upload";
import { getChatImageMaxMb } from "../services/callRate.service";

function toClientMessage(message: IMessage) {
  const obj = message.toObject();
  return obj.imageUrl ? { ...obj, imageUrl: toAbsoluteMediaUrl(obj.imageUrl) } : obj;
}

export async function listConversations(req: Request, res: Response) {
  const actor = req.actor!;
  // A partner does not see conversations with users she has blocked.
  const filter =
    actor.role === "user"
      ? // A deleted chat comes back only once a newer message arrives.
        {
          userId: actor.id,
          $or: [{ userClearedAt: null }, { $expr: { $gt: ["$lastMessage.createdAt", "$userClearedAt"] } }],
        }
      : { partnerId: actor.id, userId: { $nin: await blockedUserIdsOf(actor.id) } };

  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(50, Number(req.query.limit) || 10);

  const total = await Conversation.countDocuments(filter);
  const conversations = await Conversation.find(filter)
    .sort({ "lastMessage.createdAt": -1, createdAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  const otherIds = conversations.map((c) => (actor.role === "user" ? c.partnerId : c.userId));
  const otherById = new Map<string, { _id: unknown; name: string; avatarUrl?: string; imageUrl?: string }>();
  if (actor.role === "user") {
    const partners = await Partner.find({ _id: { $in: otherIds } }).select("name avatarUrl");
    partners.forEach((p) => otherById.set(String(p._id), p));
  } else {
    const users = await User.find({ _id: { $in: otherIds } }).select("name avatarUrl imageUrl");
    users.forEach((u) => otherById.set(String(u._id), u));
  }

  // Only the user's own blocks are flagged: nobody is told that the other side blocked them.
  const blockedByMe = new Set(actor.role === "user" ? (await blockedPartnerIdsOf(actor.id)).map(String) : []);

  const results = await Promise.all(
    conversations.map(async (c) => {
      const otherId = actor.role === "user" ? c.partnerId : c.userId;
      const other = otherById.get(String(otherId));
      const lastReadAt = actor.role === "user" ? c.userLastReadAt : c.partnerLastReadAt;
      const unreadCount = await Message.countDocuments({
        conversationId: c._id,
        senderRole: actor.role === "user" ? "partner" : "user",
        createdAt: { $gt: lastReadAt },
      });

      return {
        id: c._id,
        other: other
          ? { id: other._id, name: other.name, avatarUrl: toAbsoluteMediaUrl(other.avatarUrl || other.imageUrl) }
          : null,
        lastMessage: c.lastMessage || null,
        unreadCount,
        ...(actor.role === "user" && { isBlocked: blockedByMe.has(String(otherId)) }),
      };
    })
  );

  const maxImageMb = await getChatImageMaxMb();
  res.json({ page, limit, total, maxImageMb, conversations: results });
}

export async function getMessages(req: Request, res: Response) {
  const actor = req.actor! as { id: string; role: "user" | "partner" };
  const conversation = await assertParticipant(String(req.params.conversationId), actor);

  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 30);

  const clearedAt = actor.role === "user" ? conversation.userClearedAt : undefined;
  const messages = await Message.find({
    conversationId: conversation._id,
    ...(clearedAt && { createdAt: { $gt: clearedAt } }),
  })
    .sort({ createdAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  if (actor.role === "user") conversation.userLastReadAt = new Date();
  else conversation.partnerLastReadAt = new Date();
  await conversation.save();

  const isBlocked =
    actor.role === "user" ? await isBlockedByUser(String(conversation.partnerId), actor.id) : undefined;

  res.json({
    page,
    limit,
    ...(actor.role === "user" && { partnerId: conversation.partnerId, isBlocked }),
    messages: messages.reverse().map((m) => toClientMessage(m)),
  });
}

export async function logCall(req: Request, res: Response) {
  const actor = req.actor! as { id: string; role: "user" | "partner" };
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const { status, callerRole, durationSeconds } = req.body as {
    status?: string;
    callerRole?: string;
    durationSeconds?: number;
  };
  if (status !== "answer" && status !== "reject") {
    throw new HttpError(400, "status must be 'answer' or 'reject'");
  }
  if (callerRole !== "user" && callerRole !== "partner") {
    throw new HttpError(400, "callerRole must be 'user' or 'partner'");
  }
  if (status === "answer" && !(Number(durationSeconds) >= 0)) {
    throw new HttpError(400, "durationSeconds is required when status is 'answer'");
  }

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");

  const conversation = await getOrCreateConversation(actor.id, partnerId);
  const { message } = await postCallLogMessage(
    String(conversation._id),
    actor,
    status === "answer" ? "answered" : "declined",
    callerRole,
    status === "answer" ? Number(durationSeconds) : undefined
  );

  res.status(201).json({ conversationId: conversation._id, message });
}

// Deletes the chat for the user only. The partner keeps it, and nothing is removed from the database,
// so it is still there for reports and admin review.
export async function deleteChat(req: Request, res: Response) {
  const actor = req.actor! as { id: string; role: "user" | "partner" };
  const conversation = await assertParticipant(String(req.params.conversationId), actor);

  const now = new Date();
  conversation.userClearedAt = now;
  conversation.userLastReadAt = now;
  await conversation.save();

  res.json({ conversationId: conversation._id, deleted: true });
}

export async function sendChatMessage(req: Request, res: Response) {
  const actor = req.actor! as { id: string; role: "user" | "partner" };

  const { partnerId, message, chatRole } = req.body as {
    partnerId?: string;
    message?: string;
    chatRole?: string;
  };

  if (!partnerId || !Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Valid partnerId is required");
  if (chatRole !== "user" && chatRole !== "partner") throw new HttpError(400, "chatRole must be 'user' or 'partner'");
  if (!message || !message.trim()) throw new HttpError(400, "message is required");

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");

  const conversation = await getOrCreateConversation(actor.id, partnerId);
  const { message: saved } = await postMessageAs(String(conversation._id), actor, chatRole, message);

  broadcastNewMessage(String(conversation.userId), String(conversation.partnerId), String(conversation._id), saved);
  void pushNewChatMessage(
    String(conversation.userId),
    String(conversation.partnerId),
    String(conversation._id),
    chatRole,
    saved.text ?? "",
    String(saved._id)
  );

  res.status(201).json({ conversationId: conversation._id, message: saved });
}

export async function sendChatImage(req: Request, res: Response) {
  const actor = req.actor! as { id: string; role: "user" | "partner" };
  const file = req.file;
  if (!file) throw new HttpError(400, "image file is required");

  const imageUrl = await uploadedChatImageUrl(file);

  let conversation, message;
  try {
    ({ conversation, message } = await postImageMessage(String(req.params.conversationId), actor, imageUrl));
  } catch (err) {
    await deleteChatImage(imageUrl).catch(() => {});
    throw err;
  }

  const clientMessage = toClientMessage(message);

  broadcastNewMessage(String(conversation.userId), String(conversation.partnerId), String(conversation._id), clientMessage);
  void pushNewChatMessage(String(conversation.userId), String(conversation.partnerId), String(conversation._id), actor.role, "📷 Photo", String(message._id));

  res.status(201).json({ conversationId: conversation._id, message: clientMessage });
}
