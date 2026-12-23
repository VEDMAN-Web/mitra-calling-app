import { Types } from "mongoose";
import { CallEmoji, ICallEmoji } from "../../models/CallEmoji";
import { HttpError } from "../../common/utils/HttpError";

const DEFAULT_CALL_EMOJIS: Array<{ emoji: string; label: string; sortOrder: number }> = [
  { emoji: "❤️", label: "Love", sortOrder: 1 },
  { emoji: "😍", label: "Heart Eyes", sortOrder: 2 },
  { emoji: "🔥", label: "Fire", sortOrder: 3 },
  { emoji: "😂", label: "Laugh", sortOrder: 4 },
  { emoji: "👏", label: "Clap", sortOrder: 5 },
  { emoji: "🎉", label: "Celebrate", sortOrder: 6 },
  { emoji: "🥰", label: "Cute", sortOrder: 7 },
  { emoji: "😘", label: "Kiss", sortOrder: 8 },
];

export interface ActiveCallEmojiItem {
  id: string;
  emoji: string;
  label: string;
  sortOrder: number;
}

// In-memory cache so live call:emoji bursts hit zero DB queries; cleared whenever Admin edits emojis.
let activeCache: ActiveCallEmojiItem[] | null = null;

function invalidateCache(): void {
  activeCache = null;
}

function toActiveItem(doc: ICallEmoji): ActiveCallEmojiItem {
  return {
    id: String(doc._id),
    emoji: doc.emoji,
    label: doc.label,
    sortOrder: doc.sortOrder,
  };
}

/**
 * Seeds default free video-call emojis once when the CallEmoji collection is empty.
 */
export async function seedDefaultCallEmojis(): Promise<void> {
  const count = await CallEmoji.countDocuments();
  if (count > 0) return;
  await CallEmoji.insertMany(DEFAULT_CALL_EMOJIS.map((item) => ({ ...item, isActive: true })));
  invalidateCache();
  console.log(`Calls: seeded ${DEFAULT_CALL_EMOJIS.length} default call emojis`);
}

export async function listActiveCallEmojis(): Promise<ActiveCallEmojiItem[]> {
  if (activeCache) return activeCache;
  const docs = await CallEmoji.find({ isActive: true }).sort({ sortOrder: 1, createdAt: 1 });
  activeCache = docs.map(toActiveItem);
  return activeCache;
}

export async function listAllCallEmojis(): Promise<ICallEmoji[]> {
  return CallEmoji.find().sort({ sortOrder: 1, createdAt: 1 });
}

export async function findActiveCallEmoji(input: {
  emojiId?: string;
  emoji?: string;
}): Promise<ActiveCallEmojiItem | null> {
  const items = await listActiveCallEmojis();
  if (input.emojiId) {
    if (!Types.ObjectId.isValid(input.emojiId)) return null;
    return items.find((e) => e.id === input.emojiId) ?? null;
  }
  const normalized = input.emoji?.trim();
  if (!normalized) return null;
  return items.find((e) => e.emoji === normalized) ?? null;
}

export async function createCallEmoji(input: {
  emoji?: string;
  label?: string;
  isActive?: boolean;
  sortOrder?: number;
}): Promise<ICallEmoji> {
  const emoji = String(input.emoji ?? "").trim();
  const label = String(input.label ?? "").trim();
  if (!emoji) throw new HttpError(400, "emoji is required");
  if (!label) throw new HttpError(400, "label is required");
  if (emoji.length > 16) throw new HttpError(400, "emoji must be 16 characters or fewer");
  if (label.length > 40) throw new HttpError(400, "label must be 40 characters or fewer");

  const sortOrder = input.sortOrder !== undefined ? Number(input.sortOrder) : 0;
  if (!Number.isFinite(sortOrder)) throw new HttpError(400, "sortOrder must be a number");

  const created = await CallEmoji.create({
    emoji,
    label,
    isActive: input.isActive !== undefined ? Boolean(input.isActive) : true,
    sortOrder,
  });
  invalidateCache();
  return created;
}

export async function updateCallEmoji(
  id: string,
  input: { emoji?: string; label?: string; isActive?: boolean; sortOrder?: number }
): Promise<ICallEmoji> {
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid emoji id");

  const $set: Record<string, unknown> = {};
  if (input.emoji !== undefined) {
    const emoji = String(input.emoji).trim();
    if (!emoji || emoji.length > 16) throw new HttpError(400, "emoji must be 1 to 16 characters");
    $set.emoji = emoji;
  }
  if (input.label !== undefined) {
    const label = String(input.label).trim();
    if (!label || label.length > 40) throw new HttpError(400, "label must be 1 to 40 characters");
    $set.label = label;
  }
  if (input.isActive !== undefined) {
    $set.isActive = Boolean(input.isActive);
  }
  if (input.sortOrder !== undefined) {
    const sortOrder = Number(input.sortOrder);
    if (!Number.isFinite(sortOrder)) throw new HttpError(400, "sortOrder must be a number");
    $set.sortOrder = sortOrder;
  }
  if (Object.keys($set).length === 0) throw new HttpError(400, "Provide at least one field to update");

  const updated = await CallEmoji.findByIdAndUpdate(id, { $set }, { new: true });
  if (!updated) throw new HttpError(404, "Call emoji not found");
  invalidateCache();
  return updated;
}

export async function deleteCallEmoji(id: string): Promise<void> {
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid emoji id");
  const deleted = await CallEmoji.findByIdAndDelete(id);
  if (!deleted) throw new HttpError(404, "Call emoji not found");
  invalidateCache();
}
