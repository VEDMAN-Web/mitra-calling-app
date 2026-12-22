import { Schema, model, Document } from "mongoose";

export interface IAppLinkSet {
  termsUrl?: string;
  privacyUrl?: string;
  helpUrl?: string;
}

// One document only. A missing field means "use the default from config/appLinks.ts".
export interface IAppLinks extends Document {
  user: IAppLinkSet;
  partner: IAppLinkSet;
  updatedBy?: string;
  updatedAt?: Date;
}

const linkSetSchema = new Schema<IAppLinkSet>(
  {
    termsUrl: { type: String },
    privacyUrl: { type: String },
    helpUrl: { type: String },
  },
  { _id: false }
);

const appLinksSchema = new Schema<IAppLinks>(
  {
    user: { type: linkSetSchema, default: () => ({}) },
    partner: { type: linkSetSchema, default: () => ({}) },
    updatedBy: { type: String },
  },
  { timestamps: { createdAt: false, updatedAt: true } }
);

export const AppLinks = model<IAppLinks>("AppLinks", appLinksSchema);
