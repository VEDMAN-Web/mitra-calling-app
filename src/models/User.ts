import { Schema, model, Document, Types } from "mongoose";
import { randomInt } from "crypto";

export interface IUser extends Document {
  _id: Types.ObjectId;
  isGuest: boolean;
  deviceId?: string;
  lastDeviceId?: string;
  phone?: string;
  email?: string;
  name: string;
  age?: number;
  bio?: string;
  avatarUrl?: string;
  imageUrl?: string;
  diamondBalance: number;
  freeCallAvailable: boolean;
  freeCallsUsed: number;
  favorites: Types.ObjectId[];
  createdAt: Date;
}

const userSchema = new Schema<IUser>(
  {
    isGuest: { type: Boolean, required: true, default: false },
    deviceId: { type: String, unique: true, sparse: true, trim: true },
    lastDeviceId: { type: String, trim: true },
    phone: { type: String, unique: true, sparse: true },
    email: { type: String, unique: true, sparse: true, lowercase: true },
    name: { type: String, required: true },
    age: { type: Number, min: 18 },
    bio: { type: String },
    avatarUrl: { type: String },
    imageUrl: { type: String },
    diamondBalance: { type: Number, required: true, default: 100 },
    freeCallAvailable: { type: Boolean, required: true, default: false },
    // Free calls that connected; freeCallAvailable turns false at FREE_CALLS_LIMIT.
    freeCallsUsed: { type: Number, default: 0 },
    favorites: [{ type: Schema.Types.ObjectId, ref: "Partner", default: [] }],
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

export const User = model<IUser>("User", userSchema);

const GUEST_NAME_RANGES: [number, number][] = [
  [1000, 10000],     // 4-digit: 1000..9999
  [10000, 100000],   // 5-digit: 10000..99999
  [100000, 1000000], // 6-digit: 100000..999999
];
const GUEST_ATTEMPTS_PER_RANGE = 8;

/** Generates a random `Guest XXXX` name that does not collide with an existing user. */
export async function generateUniqueGuestName(): Promise<string> {
  for (const [min, max] of GUEST_NAME_RANGES) {
    for (let attempt = 0; attempt < GUEST_ATTEMPTS_PER_RANGE; attempt++) {
      const candidate = `Guest ${randomInt(min, max)}`;
      if (!(await User.exists({ name: candidate }))) return candidate;
    }
  }
  return `Guest ${Date.now().toString().slice(-6)}${randomInt(10, 100)}`;
}
