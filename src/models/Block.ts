import { Schema, model, Document, Types } from "mongoose";

export type BlockedBy = "user" | "partner";

export interface IBlock extends Document {
  _id: Types.ObjectId;
  partnerId: Types.ObjectId;
  userId: Types.ObjectId;
  // Who initiated this block: existing partner-blocks-user records default to "partner".
  blockedBy: BlockedBy;
  createdAt: Date;
}

const blockSchema = new Schema<IBlock>({
  partnerId: { type: Schema.Types.ObjectId, ref: "Partner", required: true },
  userId: { type: Schema.Types.ObjectId, ref: "User", required: true },
  blockedBy: { type: String, enum: ["user", "partner"], required: true, default: "partner" },
  createdAt: { type: Date, required: true, default: Date.now },
});

blockSchema.index({ partnerId: 1, userId: 1, blockedBy: 1 }, { unique: true });

export const Block = model<IBlock>("Block", blockSchema);
