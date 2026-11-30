import { Types } from "mongoose";
import { Block } from "../../models/Block";

// True when this partner has blocked this user.
export async function isBlocked(partnerId: string, userId: string): Promise<boolean> {
  return (await Block.exists({ partnerId, userId })) !== null;
}

export async function blockedUserIdsOf(partnerId: string): Promise<Types.ObjectId[]> {
  const blocks = await Block.find({ partnerId }).select("userId");
  return blocks.map((b) => b.userId);
}
