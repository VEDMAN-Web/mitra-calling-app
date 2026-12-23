import { Schema, model, Document, Types } from "mongoose";

export interface ICallEmoji extends Document {
  _id: Types.ObjectId;
  emoji: string;
  label: string;
  isActive: boolean;
  sortOrder: number;
  createdAt: Date;
  updatedAt: Date;
}

const callEmojiSchema = new Schema<ICallEmoji>(
  {
    emoji: { type: String, required: true, trim: true, maxlength: 16 },
    label: { type: String, required: true, trim: true, maxlength: 40 },
    isActive: { type: Boolean, required: true, default: true },
    sortOrder: { type: Number, required: true, default: 0 },
  },
  { timestamps: true }
);

callEmojiSchema.index({ isActive: 1, sortOrder: 1, createdAt: 1 });

export const CallEmoji = model<ICallEmoji>("CallEmoji", callEmojiSchema);
