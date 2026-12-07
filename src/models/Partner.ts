import { Schema, model, Document, Types } from "mongoose";
import { randomInt } from "crypto";

export type VerificationStatus = "not_submitted" | "in_review" | "approved" | "rejected";
export type IdDocumentType = "aadhaar" | "driving_licence" | "passport" | "voter_id";

export interface IPartner extends Document {
  _id: Types.ObjectId;
  partnerCode?: string;
  googleId?: string;
  phone?: string;
  email?: string;
  name: string;
  age?: number;
  languages: string[];
  bio?: string;
  avatarUrl?: string;
  assets?: string[];
  previewUrl?: string;
  videos?: string[];
  reels?: string[];
  isOnline: boolean;
  // True once an admin approves a partner who signed herself up via the partner app.
  // Partners the admin added directly stay false forever.
  isReal: boolean;
  // Set at creation: true for partner-app signups (phone/email OTP, Google), false for admin-created partners.
  isSelfRegistered: boolean;
  verificationStatus: VerificationStatus;
  idDocument?: {
    type: IdDocumentType;
    imageUrl: string;
  };
  selfieImageUrl?: string;
  rejectionReason?: string;
  onlineSince?: Date;
  lastSeenAt?: Date;
  createdAt: Date;
}

const partnerSchema = new Schema<IPartner>(
  {
    partnerCode: { type: String, unique: true, sparse: true },
    googleId: { type: String, unique: true, sparse: true },
    phone: { type: String, unique: true, sparse: true },
    email: { type: String, unique: true, sparse: true, lowercase: true },
    name: { type: String, required: true },
    age: { type: Number, min: 18 },
    languages: [{ type: String }],
    bio: { type: String },
    avatarUrl: { type: String },
    assets: {
      type: [String],
      validate: {
        validator: (arr: string[]) => arr.length <= 5,
        message: "assets can have at most 5 images",
      },
    },
    previewUrl: { type: String },
    videos: {
      type: [String],
      validate: {
        validator: (arr: string[]) => arr.length <= 3,
        message: "videos can have at most 3 videos",
      },
    },
    reels: { type: [String] },
    isOnline: { type: Boolean, required: true, default: false },
    isReal: { type: Boolean, required: true, default: false },
    isSelfRegistered: { type: Boolean, required: true, default: false },
    verificationStatus: {
      type: String,
      enum: ["not_submitted", "in_review", "approved", "rejected"],
      required: true,
      default: "not_submitted",
    },
    idDocument: {
      type: { type: String, enum: ["aadhaar", "driving_licence", "passport", "voter_id"] },
      imageUrl: { type: String },
    },
    selfieImageUrl: { type: String },
    rejectionReason: { type: String },
    onlineSince: { type: Date },
    lastSeenAt: { type: Date },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

const PARTNER_CODE_ATTEMPTS = 5;

function generatePartnerCode(): string {
  return `PRT${randomInt(10000, 100000)}`;
}

// Returns a PRT + 5 digit code that no partner has yet.
export async function generateUniquePartnerCode(): Promise<string> {
  for (let attempt = 0; attempt < PARTNER_CODE_ATTEMPTS; attempt++) {
    const code = generatePartnerCode();
    if (!(await Partner.exists({ partnerCode: code }))) return code;
  }
  throw new Error("Could not generate a unique partnerCode");
}

partnerSchema.pre("save", async function () {
  if (!this.isNew || this.partnerCode) return;
  this.partnerCode = await generateUniquePartnerCode();
});

// Non-real partners (admin-added, never approved as a self-registered signup) have no real
// presence to track, so they always display as online.
partnerSchema.pre("save", function () {
  if (!this.isReal) this.isOnline = true;
});

export const Partner = model<IPartner>("Partner", partnerSchema);
