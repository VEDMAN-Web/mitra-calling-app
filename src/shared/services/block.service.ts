import { Types } from "mongoose";
import { Block } from "../../models/Block";
import { HttpError } from "../../common/utils/HttpError";

// True when this partner has blocked this user.
export async function isBlocked(partnerId: string, userId: string): Promise<boolean> {
  return (await Block.exists({ partnerId, userId, blockedBy: "partner" })) !== null;
}

// True when this user has blocked this partner.
export async function isBlockedByUser(partnerId: string, userId: string): Promise<boolean> {
  return (await Block.exists({ partnerId, userId, blockedBy: "user" })) !== null;
}

// No messages go either way once one side has blocked the other. The error does not say who blocked.
export async function assertNotBlocked(partnerId: string, userId: string): Promise<void> {
  if (await Block.exists({ partnerId, userId })) throw new HttpError(403, "Message could not be delivered");
}

export async function blockedUserIdsOf(partnerId: string): Promise<Types.ObjectId[]> {
  const blocks = await Block.find({ partnerId, blockedBy: "partner" }).select("userId");
  return blocks.map((b) => b.userId);
}

export async function blockedPartnerIdsOf(userId: string): Promise<Types.ObjectId[]> {
  const blocks = await Block.find({ userId, blockedBy: "user" }).select("partnerId");
  return blocks.map((b) => b.partnerId);
}
