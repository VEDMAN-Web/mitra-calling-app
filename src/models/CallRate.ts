import { Schema, model, Document } from "mongoose";

export interface ICallRate extends Document {
  ratePerMinute: number;
}

const callRateSchema = new Schema<ICallRate>({
  ratePerMinute: { type: Number, required: true },
});

export const CallRate = model<ICallRate>("CallRate", callRateSchema);
