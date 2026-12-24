import { UploadLimit } from "../../models/UploadLimit";

// Size limits (MB) for partner photos and videos, used by both the partner app and the admin panel.
export const DEFAULT_UPLOAD_LIMITS = {
  profilePhotoMaxMb: 10,
  galleryImageMaxMb: 2,
  previewVideoMaxMb: 100,
  profileVideoMaxMb: 100,
  reelMaxMb: 50,
};

export type UploadLimitsConfig = typeof DEFAULT_UPLOAD_LIMITS;

export const UPLOAD_LIMIT_KEYS = Object.keys(DEFAULT_UPLOAD_LIMITS) as (keyof UploadLimitsConfig)[];
export const MIN_UPLOAD_LIMIT_MB = 1;
export const MAX_UPLOAD_LIMIT_MB = 500;

// Singleton settings doc. Falls back to the defaults until an admin sets values.
export async function getUploadLimits(): Promise<UploadLimitsConfig> {
  const saved = await UploadLimit.findOne();
  const limits = { ...DEFAULT_UPLOAD_LIMITS };
  for (const key of UPLOAD_LIMIT_KEYS) limits[key] = saved?.[key] ?? DEFAULT_UPLOAD_LIMITS[key];
  return limits;
}
