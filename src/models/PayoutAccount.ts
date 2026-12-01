import { Schema, model, Document, Types } from "mongoose";

export type PayoutMethod = "upi" | "bank";
export type PayoutAccountStatus = "pending" | "approved" | "rejected";

export interface IPayoutAccount extends Document {
  partnerId: Types.ObjectId;
  method: PayoutMethod;
  upiId?: string;
  accountHolder?: string;
  // Bank account number and PAN are encrypted at rest (src/common/utils/encryption.ts).
  // Only the last 4 characters are kept in the clear, for masked display.
  accountNumberEnc?: string;
  accountNumberLast4?: string;
  ifsc?: string;
  panEnc?: string;
  panLast4?: string;
  status: PayoutAccountStatus;
  rejectReason?: string;
  approvedBy?: string;
  approvedAt?: Date;
  createdAt: Date;
  updatedAt: Date;
}

const payoutAccountSchema = new Schema<IPayoutAccount>(
  {
    partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, unique: true },
    method: { type: String, enum: ["upi", "bank"], required: true },
    upiId: { type: String },
    accountHolder: { type: String },
    accountNumberEnc: { type: String },
    accountNumberLast4: { type: String },
    ifsc: { type: String },
    panEnc: { type: String },
    panLast4: { type: String },
    status: { type: String, enum: ["pending", "approved", "rejected"], required: true, default: "pending" },
    rejectReason: { type: String },
    approvedBy: { type: String },
    approvedAt: { type: Date },
  },
  { timestamps: true }
);

export const PayoutAccount = model<IPayoutAccount>("PayoutAccount", payoutAccountSchema);
