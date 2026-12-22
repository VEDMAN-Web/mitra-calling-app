import { Schema, model, Document } from "mongoose";

// Every money-affecting admin action, for "who paid what, and when" (withdrawal flow spec).
export type AdminActivityAction =
  | "withdrawal_mark_paid"
  | "withdrawal_reject"
  | "withdrawal_auto_payout"
  | "payout_account_approve"
  | "payout_account_reject"
  | "payout_account_reveal"
  | "payout_settings_update"
  | "balance_adjustment"
  | "app_links_update"
  | "moderation_settings_update";

export interface IAdminActivityLog extends Document {
  adminId: string;
  action: AdminActivityAction;
  targetType: "withdrawal" | "payout_account" | "partner" | "payout_settings" | "app_links" | "moderation_settings";
  targetId: string;
  amountPaise?: number;
  meta?: Record<string, unknown>;
  createdAt: Date;
}

const adminActivityLogSchema = new Schema<IAdminActivityLog>(
  {
    adminId: { type: String, required: true },
    action: {
      type: String,
      enum: [
        "withdrawal_mark_paid",
        "withdrawal_reject",
        "withdrawal_auto_payout",
        "payout_account_approve",
        "payout_account_reject",
        "payout_account_reveal",
        "payout_settings_update",
        "balance_adjustment",
        "app_links_update",
        "moderation_settings_update",
      ],
      required: true,
    },
    targetType: {
      type: String,
      enum: ["withdrawal", "payout_account", "partner", "payout_settings", "app_links", "moderation_settings"],
      required: true,
    },
    targetId: { type: String, required: true },
    amountPaise: { type: Number },
    meta: { type: Schema.Types.Mixed },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

adminActivityLogSchema.index({ targetType: 1, targetId: 1, createdAt: -1 });

export const AdminActivityLog = model<IAdminActivityLog>("AdminActivityLog", adminActivityLogSchema);
