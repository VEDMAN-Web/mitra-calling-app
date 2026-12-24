import mongoose, { Types } from "mongoose";
import { QuickMessage, IQuickMessage } from "../../models/QuickMessage";
import { HttpError } from "../../common/utils/HttpError";

const DEFAULT_ENGLISH_MESSAGES: Array<{ text: string; sortOrder: number }> = [
  { text: "Hi! How are you?", sortOrder: 1 },
  { text: "Hey, free to talk right now?", sortOrder: 2 },
  { text: "Nice to meet you!", sortOrder: 3 },
  { text: "Can we connect on a video call?", sortOrder: 4 },
  { text: "How is your day going?", sortOrder: 5 },
];

const DEFAULT_HINDI_MESSAGES: Array<{ text: string; sortOrder: number }> = [
  { text: "नमस्ते! कैसे हो आप?", sortOrder: 6 },
  { text: "क्या आप अभी बात करने के लिए फ्री हैं?", sortOrder: 7 },
  { text: "आपसे मिलकर बहुत अच्छा लगा!", sortOrder: 8 },
  { text: "क्या हम वीडियो कॉल पर बात कर सकते हैं?", sortOrder: 9 },
  { text: "आज आपका दिन कैसा जा रहा है?", sortOrder: 10 },
];

const HINDI_SEED_FLAG = "quick_messages_hindi_v1";

// In-memory cache so User App reads stay fast; cleared whenever Admin modifies messages.
let activeCache: string[] | null = null;

function invalidateCache(): void {
  activeCache = null;
}

/**
 * Seeds default English + Hindi quick messages once without overwriting admin edits/deletes.
 */
export async function seedDefaultQuickMessages(): Promise<void> {
  const count = await QuickMessage.countDocuments();
  const seedFlags = mongoose.connection.db?.collection<{ _id: string; seededAt?: Date }>("seed_flags");

  if (count === 0) {
    const allDefaults = [...DEFAULT_ENGLISH_MESSAGES, ...DEFAULT_HINDI_MESSAGES];
    await QuickMessage.insertMany(allDefaults.map((item) => ({ ...item, isActive: true })));
    if (seedFlags) {
      await seedFlags.updateOne({ _id: HINDI_SEED_FLAG }, { $set: { seededAt: new Date() } }, { upsert: true });
    }
    invalidateCache();
    console.log(`QuickMessages: seeded ${allDefaults.length} default quick messages`);
    return;
  }

  if (!seedFlags) return;
  const alreadySeeded = await seedFlags.findOne({ _id: HINDI_SEED_FLAG });
  if (alreadySeeded) return;

  const existingTexts = new Set(
    (await QuickMessage.find({ text: { $in: DEFAULT_HINDI_MESSAGES.map((m) => m.text) } }).select("text")).map(
      (doc) => doc.text
    )
  );
  const toInsert = DEFAULT_HINDI_MESSAGES.filter((item) => !existingTexts.has(item.text));
  if (toInsert.length > 0) {
    await QuickMessage.insertMany(toInsert.map((item) => ({ ...item, isActive: true })));
    invalidateCache();
    console.log(`QuickMessages: seeded ${toInsert.length} default Hindi quick messages`);
  }
  await seedFlags.updateOne({ _id: HINDI_SEED_FLAG }, { $set: { seededAt: new Date() } }, { upsert: true });
}

export async function listActiveQuickMessages(): Promise<string[]> {
  if (activeCache) return activeCache;
  const docs = await QuickMessage.find({ isActive: true }).sort({ sortOrder: 1, createdAt: 1 }).select("text");
  activeCache = docs.map((doc) => doc.text);
  return activeCache;
}

export async function listAllQuickMessages(): Promise<IQuickMessage[]> {
  return QuickMessage.find().sort({ sortOrder: 1, createdAt: 1 });
}

export async function createQuickMessage(input: {
  text?: string;
  isActive?: boolean;
  sortOrder?: number;
}): Promise<IQuickMessage> {
  const text = String(input.text ?? "").trim();
  if (!text) throw new HttpError(400, "text is required");
  if (text.length > 500) throw new HttpError(400, "text must be 500 characters or fewer");

  const sortOrder = input.sortOrder !== undefined ? Number(input.sortOrder) : 0;
  if (!Number.isFinite(sortOrder)) throw new HttpError(400, "sortOrder must be a number");

  const created = await QuickMessage.create({
    text,
    isActive: input.isActive !== undefined ? Boolean(input.isActive) : true,
    sortOrder,
  });
  invalidateCache();
  return created;
}

export async function updateQuickMessage(
  id: string,
  input: { text?: string; isActive?: boolean; sortOrder?: number }
): Promise<IQuickMessage> {
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Valid quick message id is required");

  const updates: Partial<Pick<IQuickMessage, "text" | "isActive" | "sortOrder">> = {};
  if (input.text !== undefined) {
    const text = String(input.text).trim();
    if (!text) throw new HttpError(400, "text cannot be empty");
    if (text.length > 500) throw new HttpError(400, "text must be 500 characters or fewer");
    updates.text = text;
  }
  if (input.isActive !== undefined) {
    updates.isActive = Boolean(input.isActive);
  }
  if (input.sortOrder !== undefined) {
    const sortOrder = Number(input.sortOrder);
    if (!Number.isFinite(sortOrder)) throw new HttpError(400, "sortOrder must be a number");
    updates.sortOrder = sortOrder;
  }

  const updated = await QuickMessage.findByIdAndUpdate(id, { $set: updates }, { new: true });
  if (!updated) throw new HttpError(404, "Quick message not found");
  invalidateCache();
  return updated;
}

export async function deleteQuickMessage(id: string): Promise<void> {
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Valid quick message id is required");
  const deleted = await QuickMessage.findByIdAndDelete(id);
  if (!deleted) throw new HttpError(404, "Quick message not found");
  invalidateCache();
}
