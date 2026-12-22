import { Schema, model, Document, Types } from "mongoose";

export type CallType = "video";
export type CallStatus = "pending" | "ongoing" | "declined" | "completed" | "missed";
export type CallInitiator = "user" | "partner";

export interface ICallLog extends Document {
  _id: Types.ObjectId;
  callerId: Types.ObjectId;
  partnerId: Types.ObjectId;
  type: CallType;
  status: CallStatus;
  initiatedBy: CallInitiator;
  requestedAt: Date;
  acceptedAt?: Date;
  endedAt?: Date;
  lastActiveAt?: Date;
  durationSeconds?: number;
  diamondsCharged: number;
  isCloudVideo?: boolean;
  videoUrl?: string;
  isFreeTrial?: boolean;
  freeTrialSeconds?: number;
}

const callLogSchema = new Schema<ICallLog>({
  callerId: { type: Schema.Types.ObjectId, ref: "User", required: true },
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true },
  type: { type: String, enum: ["video"], required: true },
  status: { type: String, enum: ["pending", "ongoing", "declined", "completed", "missed"], required: true, default: "pending" },
  initiatedBy: { type: String, enum: ["user", "partner"], required: true, default: "user" },
  requestedAt: { type: Date, required: true, default: Date.now },
  acceptedAt: { type: Date },
  endedAt: { type: Date },
  lastActiveAt: { type: Date },
  durationSeconds: { type: Number },
  diamondsCharged: { type: Number, required: true, default: 0 },
  isCloudVideo: { type: Boolean, default: false },
  videoUrl: { type: String },
  isFreeTrial: { type: Boolean, default: false },
  freeTrialSeconds: { type: Number, default: 0 },
});

export const CallLog = model<ICallLog>("CallLog", callLogSchema);
