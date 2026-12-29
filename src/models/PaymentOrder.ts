import { Schema, model, Document, Types } from "mongoose";

export type PaymentOrderStatus = "created" | "paid";

// One real-money diamond purchase. Diamonds are credited only when the status moves
// from "created" to "paid", so a payment can never be credited twice.
export interface IPaymentOrder extends Document {
  userId: Types.ObjectId;
  packageId: Types.ObjectId;
  diamonds: number;
  amountPaise: number;
  currency: string;
  provider: "razorpay" | "google_play";
  providerOrderId: string; // Razorpay order id, or the Google Play purchase token
  providerPaymentId?: string;
  status: PaymentOrderStatus;
  paidAt?: Date;
  // Razorpay sales chosen on Google's payment screen: its token, and when the sale was reported to Google.
  playToken?: string;
  playReportedAt?: Date;
  createdAt: Date;
}

const paymentOrderSchema = new Schema<IPaymentOrder>(
  {
    userId: { type: Schema.Types.ObjectId, ref: "User", required: true, index: true },
    packageId: { type: Schema.Types.ObjectId, ref: "DiamondPackage", required: true },
    diamonds: { type: Number, required: true },
    amountPaise: { type: Number, required: true },
    currency: { type: String, required: true, default: "INR" },
    provider: { type: String, enum: ["razorpay", "google_play"], required: true },
    providerOrderId: { type: String, required: true, unique: true },
    providerPaymentId: { type: String },
    status: { type: String, enum: ["created", "paid"], required: true, default: "created" },
    paidAt: { type: Date },
    playToken: { type: String },
    playReportedAt: { type: Date },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

export const PaymentOrder = model<IPaymentOrder>("PaymentOrder", paymentOrderSchema);
