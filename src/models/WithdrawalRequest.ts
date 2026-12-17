import { Schema, model, Document, Types } from "mongoose";
import { PayoutMethod } from "./PayoutAccount";

export type WithdrawalStatus = "requested" | "processing" | "paid" | "rejected";
export type WithdrawalPayoutMode = "manual" | "razorpayx";

// Masked snapshot of where the money goes, safe to show in lists.
export interface PayToMasked {
  method: PayoutMethod;
  maskedTo: string; // e.g. "UPI ••••@okaxis" or "Bank ••••1234"
}

export interface IWithdrawalRequest extends Document {
  partnerId: Types.ObjectId;
  amountPaise: number;
  // Full payout details at the moment of the request, encrypted. If she edits her payout
  // account later, a request made before the edit still pays to these original details.
  payToEnc: string;
  payToMasked: PayToMasked;
  status: WithdrawalStatus;
  payoutMode: WithdrawalPayoutMode;
  razorpayContactId?: string;
  razorpayFundAccountId?: string;
  razorpayPayoutId?: string;
  failureReason?: string;
  utr?: string;
  rejectReason?: string;
  requestedAt: Date;
  processedAt?: Date;
  processedBy?: string;
  ledgerTxId?: Types.ObjectId;
}

const withdrawalRequestSchema = new Schema<IWithdrawalRequest>({
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, index: true },
  amountPaise: { type: Number, required: true },
  payToEnc: { type: String, required: true },
  payToMasked: {
    method: { type: String, enum: ["upi", "bank"], required: true },
    maskedTo: { type: String, required: true },
  },
  status: { type: String, enum: ["requested", "processing", "paid", "rejected"], required: true, default: "requested" },
  payoutMode: { type: String, enum: ["manual", "razorpayx"], required: true, default: "manual" },
  razorpayContactId: { type: String },
  razorpayFundAccountId: { type: String },
  razorpayPayoutId: { type: String, unique: true, sparse: true },
  failureReason: { type: String },
  utr: { type: String },
  rejectReason: { type: String },
  requestedAt: { type: Date, required: true, default: Date.now },
  processedAt: { type: Date },
  processedBy: { type: String },
  ledgerTxId: { type: Schema.Types.ObjectId, ref: "PartnerTransaction" },
});

// At most one active (waiting or in-flight) request per partner, enforced at the DB level.
withdrawalRequestSchema.index(
  { partnerId: 1 },
  { unique: true, partialFilterExpression: { status: { $in: ["requested", "processing"] } } }
);
withdrawalRequestSchema.index({ status: 1, requestedAt: -1 });

export const WithdrawalRequest = model<IWithdrawalRequest>("WithdrawalRequest", withdrawalRequestSchema);
