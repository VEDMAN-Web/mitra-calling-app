import fs from "fs";
import path from "path";
import multer from "multer";
import { HttpError } from "../common/utils/HttpError";
import { uploadToCloudinary, isCloudinaryUrl, deleteFromCloudinary } from "../common/utils/cloudinary";

export { toAbsoluteMediaUrl } from "../common/utils/cloudinary";

export const UPLOADS_ROOT = path.join(process.cwd(), "uploads");
const PARTNER_DOCS_DIR = path.join(UPLOADS_ROOT, "partners");
const USER_IMAGES_DIR = path.join(UPLOADS_ROOT, "users");
export const PARTNER_PREVIEW_CLIPS_DIR = path.join(UPLOADS_ROOT, "partnerPreviewClips");
const PARTNER_REELS_DIR = path.join(UPLOADS_ROOT, "partnerReels");
const CHAT_IMAGES_DIR = path.join(UPLOADS_ROOT, "chat");

fs.mkdirSync(PARTNER_DOCS_DIR, { recursive: true });
fs.mkdirSync(USER_IMAGES_DIR, { recursive: true });
fs.mkdirSync(PARTNER_PREVIEW_CLIPS_DIR, { recursive: true });
fs.mkdirSync(PARTNER_REELS_DIR, { recursive: true });
fs.mkdirSync(CHAT_IMAGES_DIR, { recursive: true });

function makeStorage(dir: string) {
  return multer.diskStorage({
    destination: (_req, _file, cb) => cb(null, dir),
    filename: (_req, file, cb) => {
      const ext = path.extname(file.originalname);
      cb(null, `${Date.now()}-${Math.round(Math.random() * 1e9)}${ext}`);
    },
  });
}

export const uploadPartnerDocs = multer({
  storage: makeStorage(PARTNER_DOCS_DIR),
  limits: { fileSize: 10 * 1024 * 1024 },
});

export const uploadUserImage = multer({
  storage: makeStorage(USER_IMAGES_DIR),
  limits: { fileSize: 10 * 1024 * 1024 },
});

export const uploadPartnerAssets = multer({
  storage: makeStorage(PARTNER_DOCS_DIR),
  limits: { fileSize: 2 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith("image/")) {
      cb(new HttpError(400, "assets must be image files"));
      return;
    }
    cb(null, true);
  },
});

export const uploadPartnerPreviewVideo = multer({
  storage: makeStorage(PARTNER_PREVIEW_CLIPS_DIR),
  limits: { fileSize: 200 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith("video/")) {
      cb(new Error("previewVideo must be a video file"));
      return;
    }
    cb(null, true);
  },
});

export const uploadPartnerVideos = multer({
  storage: makeStorage(PARTNER_PREVIEW_CLIPS_DIR),
  limits: { fileSize: 100 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith("video/")) {
      cb(new HttpError(400, "videos must be video files"));
      return;
    }
    cb(null, true);
  },
});

export const uploadPartnerReel = multer({
  storage: makeStorage(PARTNER_REELS_DIR),
  limits: { fileSize: 50 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith("video/")) {
      cb(new HttpError(400, "reel must be a video file"));
      return;
    }
    cb(null, true);
  },
});

export const uploadPartnersCsv = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    const isCsv = file.mimetype === "text/csv" || file.mimetype === "application/vnd.ms-excel" || /\.csv$/i.test(file.originalname);
    if (!isCsv) {
      cb(new HttpError(400, "file must be a CSV file"));
      return;
    }
    cb(null, true);
  },
});

const VIDEO_FIELDS = new Set(["previewVideo", "videos"]);

export const uploadPartnerMedia = multer({
  storage: multer.diskStorage({
    destination: (_req, file, cb) => cb(null, VIDEO_FIELDS.has(file.fieldname) ? PARTNER_PREVIEW_CLIPS_DIR : PARTNER_DOCS_DIR),
    filename: (_req, file, cb) => {
      const ext = path.extname(file.originalname);
      cb(null, `${Date.now()}-${Math.round(Math.random() * 1e9)}${ext}`);
    },
  }),
  limits: { fileSize: 200 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (VIDEO_FIELDS.has(file.fieldname) && !file.mimetype.startsWith("video/")) {
      cb(new Error(`${file.fieldname} must be a video file`));
      return;
    }
    cb(null, true);
  },
});

// One chat image per message: multer's .single() already rejects more than one file for the field.
export const uploadChatImage = multer({
  storage: makeStorage(CHAT_IMAGES_DIR),
  limits: { fileSize: 2 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith("image/")) {
      cb(new HttpError(400, "image must be an image file"));
      return;
    }
    cb(null, true);
  },
});

async function uploadAndCleanup(file: Express.Multer.File, remotePath: string): Promise<string> {
  try {
    return await uploadToCloudinary(file.path, remotePath);
  } finally {
    await fs.promises.unlink(file.path).catch(() => {});
  }
}

export function uploadedFileUrl(file: Express.Multer.File): Promise<string> {
  return uploadAndCleanup(file, `partners/${file.filename}`);
}

export function uploadedUserFileUrl(file: Express.Multer.File): Promise<string> {
  return uploadAndCleanup(file, `users/${file.filename}`);
}

export function uploadedPreviewClipUrl(filename: string): string {
  return `/uploads/partnerPreviewClips/${filename}`;
}

export function uploadedChatImageUrl(file: Express.Multer.File): Promise<string> {
  return uploadAndCleanup(file, `chat/${file.filename}`);
}

export async function deleteUserImage(imageUrl: string): Promise<void> {
  if (isCloudinaryUrl(imageUrl)) return deleteFromCloudinary(imageUrl);
  if (!imageUrl.startsWith("/uploads/users/")) return;
  const filePath = path.join(USER_IMAGES_DIR, path.basename(imageUrl));
  try {
    await fs.promises.unlink(filePath);
  } catch (err) {
    if ((err as NodeJS.ErrnoException).code !== "ENOENT") throw err;
  }
}

export async function deletePartnerFile(fileUrl: string): Promise<void> {
  if (isCloudinaryUrl(fileUrl)) return deleteFromCloudinary(fileUrl);
  if (!fileUrl.startsWith("/uploads/partners/")) return;
  const filePath = path.join(PARTNER_DOCS_DIR, path.basename(fileUrl));
  try {
    await fs.promises.unlink(filePath);
  } catch (err) {
    if ((err as NodeJS.ErrnoException).code !== "ENOENT") throw err;
  }
}

export async function deleteChatImage(imageUrl: string): Promise<void> {
  await deleteFromCloudinary(imageUrl);
}
