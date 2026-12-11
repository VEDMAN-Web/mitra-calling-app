import { Request, Response } from "express";
import { Types } from "mongoose";
import { Conversation } from "../../models/Conversation";
import { Message } from "../../models/Message";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { toAbsoluteMediaUrl } from "../../common/utils/cloudinary";

type PopulatedParty = { _id: Types.ObjectId; name?: string; phone?: string; avatarUrl?: string } | null;

export async function listChatConversations(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const { userId, partnerId, search } = req.query as Record<string, string | undefined>;

  const filter: Record<string, unknown> = {};
  if (userId) {
    if (!Types.ObjectId.isValid(userId)) throw new HttpError(400, "Invalid userId");
    filter.userId = userId;
  }
  if (partnerId) {
    if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partnerId");
    filter.partnerId = partnerId;
  }

  if (search?.trim()) {
    const regex = new RegExp(search.trim(), "i");
    const [matchedUsers, matchedPartners] = await Promise.all([
      User.find({ name: regex }).select("_id"),
      Partner.find({ name: regex }).select("_id"),
    ]);
    filter.$or = [
      { userId: { $in: matchedUsers.map((u) => u._id) } },
      { partnerId: { $in: matchedPartners.map((p) => p._id) } },
    ];
  }

  const [conversations, total] = await Promise.all([
    Conversation.find(filter)
      .sort({ "lastMessage.createdAt": -1, createdAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit)
      .populate("userId", "name phone avatarUrl")
      .populate("partnerId", "name phone avatarUrl"),
    Conversation.countDocuments(filter),
  ]);

  res.json({
    page,
    limit,
    total,
    conversations: conversations.map((c) => {
      const user = c.userId as unknown as PopulatedParty;
      const partner = c.partnerId as unknown as PopulatedParty;
      return {
        id: c._id,
        user: user ? { id: user._id, name: user.name ?? null, phone: user.phone ?? null, avatarUrl: toAbsoluteMediaUrl(user.avatarUrl) } : null,
        partner: partner
          ? { id: partner._id, name: partner.name ?? null, phone: partner.phone ?? null, avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) }
          : null,
        lastMessage: c.lastMessage || null,
        createdAt: c.createdAt,
      };
    }),
  });
}

export async function getChatMessages(req: Request, res: Response) {
  const conversationId = String(req.params.conversationId);
  if (!Types.ObjectId.isValid(conversationId)) throw new HttpError(400, "Invalid conversation id");

  const conversation = await Conversation.findById(conversationId)
    .populate("userId", "name phone avatarUrl")
    .populate("partnerId", "name phone avatarUrl");
  if (!conversation) throw new HttpError(404, "Conversation not found");

  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 30);

  const [messages, total] = await Promise.all([
    Message.find({ conversationId })
      .sort({ createdAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
    Message.countDocuments({ conversationId }),
  ]);

  const user = conversation.userId as unknown as PopulatedParty;
  const partner = conversation.partnerId as unknown as PopulatedParty;

  res.json({
    page,
    limit,
    total,
    conversation: {
      id: conversation._id,
      user: user ? { id: user._id, name: user.name ?? null, phone: user.phone ?? null, avatarUrl: toAbsoluteMediaUrl(user.avatarUrl) } : null,
      partner: partner
        ? { id: partner._id, name: partner.name ?? null, phone: partner.phone ?? null, avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) }
        : null,
    },
    messages: messages.reverse().map((m) => {
      const obj = m.toObject();
      return obj.imageUrl ? { ...obj, imageUrl: toAbsoluteMediaUrl(obj.imageUrl) } : obj;
    }),
  });
}
