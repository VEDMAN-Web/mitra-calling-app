import { Schema, model, Document, Types } from "mongoose";

export type NotificationType =
  | "verification_approved"
  | "verification_rejected"
  | "call_missed"
  | "gift_received"
  | "withdrawal_paid"
  | "withdrawal_rejected"
  | "payout_account_approved"
  | "payout_account_rejected";

export interface INotification extends Document {
  _id: Types.ObjectId;
  partnerId: Types.ObjectId;
  type: NotificationType;
  title: string;
  body: string;
  data?: Record<string, unknown>;
  readAt?: Date;
  createdAt: Date;
}

const notificationSchema = new Schema<INotification>(
  {
    partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, index: true },
    type: {
      type: String,
      enum: [
        "verification_approved",
        "verification_rejected",
        "call_missed",
        "gift_received",
        "withdrawal_paid",
        "withdrawal_rejected",
        "payout_account_approved",
        "payout_account_rejected",
      ],
      required: true,
    },
    title: { type: String, required: true },
    body: { type: String, required: true },
    data: { type: Schema.Types.Mixed },
    readAt: { type: Date },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

notificationSchema.index({ partnerId: 1, createdAt: -1 });

export const Notification = model<INotification>("Notification", notificationSchema);
