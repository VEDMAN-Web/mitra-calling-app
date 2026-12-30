import { Schema, model, Document } from "mongoose";

// Tracks how many free trial calls a physical device (by persistent deviceId) has used
// across all guest and registered accounts on that device.
export interface IDeviceFreeTrial extends Document {
  deviceId: string;
  freeCallsUsed: number;
  createdAt: Date;
  updatedAt: Date;
}

const deviceFreeTrialSchema = new Schema<IDeviceFreeTrial>(
  {
    deviceId: { type: String, required: true, unique: true, trim: true },
    freeCallsUsed: { type: Number, required: true, default: 0, min: 0 },
  },
  { timestamps: true }
);

export const DeviceFreeTrial = model<IDeviceFreeTrial>("DeviceFreeTrial", deviceFreeTrialSchema);
