import { Schema, model, Document, Types } from "mongoose";

export interface IAttendance extends Document {
  partnerId: Types.ObjectId;
  date: string; // YYYY-MM-DD
  fixedPayAmount: number;
  // True once she has been online long enough that day for fixed_pay to be written to the ledger.
  fixedPayAwarded: boolean;
  firstOnlineAt: Date;
  onlineSeconds: number;
}

const attendanceSchema = new Schema<IAttendance>({
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true, index: true },
  date: { type: String, required: true },
  fixedPayAmount: { type: Number, required: true, default: 0 },
  fixedPayAwarded: { type: Boolean, required: true, default: false },
  firstOnlineAt: { type: Date, required: true, default: Date.now },
  onlineSeconds: { type: Number, required: true, default: 0 },
});

attendanceSchema.index({ partnerId: 1, date: 1 }, { unique: true });

export const Attendance = model<IAttendance>("Attendance", attendanceSchema);
