import { Types } from "mongoose";
import { Block } from "../../models/Block";

// True when this partner has blocked this user.
export async function isBlocked(partnerId: string, userId: string): Promise<boolean> {
  return (await Block.exists({ partnerId, userId, blockedBy: "partner" })) !== null;
}

// True when this user has blocked this partner.
export async function isBlockedByUser(partnerId: string, userId: string): Promise<boolean> {
  return (await Block.exists({ partnerId, userId, blockedBy: "user" })) !== null;
}

export async function blockedUserIdsOf(partnerId: string): Promise<Types.ObjectId[]> {
  const blocks = await Block.find({ partnerId, blockedBy: "partner" }).select("userId");
  return blocks.map((b) => b.userId);
}

export async function blockedPartnerIdsOf(userId: string): Promise<Types.ObjectId[]> {
  const blocks = await Block.find({ userId, blockedBy: "user" }).select("partnerId");
  return blocks.map((b) => b.partnerId);
}
