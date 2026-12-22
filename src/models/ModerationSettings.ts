import { Schema, model, Document } from "mongoose";

// One document only. A missing field means "use .env / the built-in default" (see common/moderation/config.ts).
export interface IModerationSettings extends Document {
  enabled?: boolean;
  threshold?: number;
  videoThreshold?: number;
  scanAdmin?: boolean;
  updatedBy?: string;
  updatedAt?: Date;
}

const moderationSettingsSchema = new Schema<IModerationSettings>(
  {
    enabled: { type: Boolean },
    threshold: { type: Number, min: 0, max: 1 },
    videoThreshold: { type: Number, min: 0, max: 1 },
    scanAdmin: { type: Boolean },
    updatedBy: { type: String },
  },
  { timestamps: { createdAt: false, updatedAt: true } }
);

export const ModerationSettings = model<IModerationSettings>("ModerationSettings", moderationSettingsSchema);
