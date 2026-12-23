import { Schema, model, Document } from "mongoose";

export interface ICallRate extends Document {
  ratePerMinute: number;
  partnerInrPerCallDiamond?: number;
  partnerInrPerGiftDiamond?: number;
  realPartnerUnarchiveHours?: number;
  chatImageMaxMb?: number;
}

const callRateSchema = new Schema<ICallRate>({
  ratePerMinute: { type: Number, required: true },
  partnerInrPerCallDiamond: { type: Number },
  partnerInrPerGiftDiamond: { type: Number },
  realPartnerUnarchiveHours: { type: Number },
  chatImageMaxMb: { type: Number },
});

export const CallRate = model<ICallRate>("CallRate", callRateSchema);
