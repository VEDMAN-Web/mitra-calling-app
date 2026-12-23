import { Schema, model, Document, Types } from "mongoose";

export interface IQuickMessage extends Document {
  _id: Types.ObjectId;
  text: string;
  isActive: boolean;
  sortOrder: number;
  createdAt: Date;
  updatedAt: Date;
}

const quickMessageSchema = new Schema<IQuickMessage>(
  {
    text: { type: String, required: true, trim: true, maxlength: 500 },
    isActive: { type: Boolean, required: true, default: true },
    sortOrder: { type: Number, required: true, default: 0 },
  },
  { timestamps: true }
);

quickMessageSchema.index({ isActive: 1, sortOrder: 1, createdAt: 1 });

export const QuickMessage = model<IQuickMessage>("QuickMessage", quickMessageSchema);
