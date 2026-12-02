import { Schema, model, Document } from "mongoose";

export interface IDiamondPackage extends Document {
  id: string;
  diamonds: number;
  label: string;
  priceInr: number;
  bestValue?: boolean;
  // Purchasing this package unlocks VIP for the user (User.isVipUnlock), permanently.
  vipUnlock?: boolean;
  createdAt: Date;
}

const diamondPackageSchema = new Schema<IDiamondPackage>(
  {
    id: { type: String, required: true, unique: true },
    diamonds: { type: Number, required: true },
    label: { type: String, required: true },
    priceInr: { type: Number, required: true },
    bestValue: { type: Boolean },
    vipUnlock: { type: Boolean },
  },
  { timestamps: { createdAt: true, updatedAt: false } }
);

export const DiamondPackage = model<IDiamondPackage>("DiamondPackage", diamondPackageSchema);
