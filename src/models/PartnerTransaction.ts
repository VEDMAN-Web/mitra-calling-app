import { Schema, model, Document, Types } from "mongoose";

export type PartnerTransactionType =
  | "gift_bonus"
  | "fixed_pay"
  | "call_pay"
  | "withdrawal"
  | "withdrawal_reversal"
  | "adjustment";

export interface IPartnerTransaction extends Document {
  partnerId: Types.ObjectId;
  type: PartnerTransactionType;
  amountDiamonds?: number;
  amountInr?: number;
  // Signed: negative for withdrawal, positive for earnings/reversal, either sign for adjustment.
  amountPaise?: number;
  // When this money can be withdrawn. Earnings lines hold until the next IST day; everything
  // else (withdrawal, withdrawal_reversal, adjustment) is available immediately.
  availableAt?: Date;
  meta?: Record<string, unknown>;
  createdAt: Date;
}

const partnerTransactionSchema = new Schema<IPartnerTransaction>(
  {
    partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, index: true },
    type: {
      type: String,
      enum: ["gift_bonus", "fixed_pay", "call_pay", "withdrawal", "withdrawal_reversal", "adjustment"],
      required: true,
    },
    amountDiamonds: { type: Number },
    amountInr: { type: Number },
    amountPaise: { type: Number },
    availableAt: { type: Date },
    meta: { type: Schema.Types.Mixed },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

export const PartnerTransaction = model<IPartnerTransaction>("PartnerTransaction", partnerTransactionSchema);
