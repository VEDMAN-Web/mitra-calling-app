import { Schema, model, Document } from "mongoose";

export interface ICallRate extends Document {
  vipRatePerMinute: number;
  normalRatePerMinute: number;
}

const callRateSchema = new Schema<ICallRate>({
  vipRatePerMinute: { type: Number, required: true },
  normalRatePerMinute: { type: Number, required: true },
});

export const CallRate = model<ICallRate>("CallRate", callRateSchema);
