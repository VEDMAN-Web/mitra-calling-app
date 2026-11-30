import { Schema, model, Document, Types } from "mongoose";

export interface IBlock extends Document {
  _id: Types.ObjectId;
  partnerId: Types.ObjectId;
  userId: Types.ObjectId;
  createdAt: Date;
}

const blockSchema = new Schema<IBlock>({
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true },
  userId: { type: Schema.Types.ObjectId, ref: "User", required: true },
  createdAt: { type: Date, required: true, default: Date.now },
});

blockSchema.index({ partnerId: 1, userId: 1 }, { unique: true });

export const Block = model<IBlock>("Block", blockSchema);
