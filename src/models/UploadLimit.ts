import { Schema, model, Document } from "mongoose";

export interface IUploadLimit extends Document {
  profilePhotoMaxMb?: number;
  galleryImageMaxMb?: number;
  previewVideoMaxMb?: number;
  profileVideoMaxMb?: number;
  reelMaxMb?: number;
}

const uploadLimitSchema = new Schema<IUploadLimit>({
  profilePhotoMaxMb: { type: Number },
  galleryImageMaxMb: { type: Number },
  previewVideoMaxMb: { type: Number },
  profileVideoMaxMb: { type: Number },
  reelMaxMb: { type: Number },
});

export const UploadLimit = model<IUploadLimit>("UploadLimit", uploadLimitSchema);
