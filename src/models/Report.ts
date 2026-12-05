import { Schema, model, Document, Types } from "mongoose";

export const REPORT_REASONS = ["underage", "sexual_harassment", "abusive", "spam", "fake_profile", "other"] as const;
export type ReportReason = (typeof REPORT_REASONS)[number];
export type ReportStatus = "open" | "resolved";
export type ReportedBy = "user" | "partner";

export interface IReport extends Document {
  _id: Types.ObjectId;
  partnerId: Types.ObjectId;
  userId: Types.ObjectId;
  // Who filed this report: existing partner-reports-user records default to "partner".
  reportedBy: ReportedBy;
  reason: ReportReason;
  note?: string;
  status: ReportStatus;
  resolvedAt?: Date;
  createdAt: Date;
}

const reportSchema = new Schema<IReport>({
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, index: true },
  userId: { type: Schema.Types.ObjectId, ref: "User", required: true, index: true },
  reportedBy: { type: String, enum: ["user", "partner"], required: true, default: "partner" },
  reason: { type: String, enum: REPORT_REASONS, required: true },
  note: { type: String, maxlength: 500 },
  status: { type: String, enum: ["open", "resolved"], required: true, default: "open" },
  resolvedAt: { type: Date },
  createdAt: { type: Date, required: true, default: Date.now },
});

export const Report = model<IReport>("Report", reportSchema);
