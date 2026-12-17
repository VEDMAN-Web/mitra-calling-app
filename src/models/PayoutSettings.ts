import { Schema, model, Document } from "mongoose";

export interface IPayoutSettings extends Document {
  autoPayoutEnabled: boolean;
  updatedBy?: string;
  updatedAt?: Date;
}

const payoutSettingsSchema = new Schema<IPayoutSettings>(
  {
    autoPayoutEnabled: { type: Boolean, required: true, default: false },
    updatedBy: { type: String },
  },
  { timestamps: { createdAt: false, updatedAt: true } }
);

export const PayoutSettings = model<IPayoutSettings>("PayoutSettings", payoutSettingsSchema);
