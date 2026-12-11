import { v2 as cloudinary } from "cloudinary";
import { HttpError } from "./HttpError";

cloudinary.config({
  cloud_name: process.env.CLOUDINARY_CLOUD_NAME,
  api_key: process.env.CLOUDINARY_API_KEY,
  api_secret: process.env.CLOUDINARY_API_SECRET,
  secure: true,
});

type CloudinaryResourceType = "image" | "video" | "raw";

const CLOUDINARY_URL_PATTERN =
  /^https?:\/\/res\.cloudinary\.com\/[^/]+\/(image|video|raw)\/upload\/(?:[^/]+\/)*v\d+\/(.+)\.[^./]+$/i;

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new HttpError(500, `${name} is not configured`);
  return value;
}

function parseCloudinaryUrl(url: string): { resourceType: CloudinaryResourceType; publicId: string } | null {
  const match = url.match(CLOUDINARY_URL_PATTERN);
  if (!match) return null;
  return { resourceType: match[1] as CloudinaryResourceType, publicId: match[2] };
}

export function isCloudinaryUrl(url?: string): boolean {
  return !!url && /^https?:\/\/res\.cloudinary\.com\//i.test(url);
}

export async function uploadToCloudinary(localFilePath: string, remotePath: string): Promise<string> {
  requireEnv("CLOUDINARY_CLOUD_NAME");
  const result = await cloudinary.uploader.upload(localFilePath, {
    public_id: remotePath,
    resource_type: "auto",
    overwrite: true,
  });
  return result.secure_url;
}

export async function deleteFromCloudinary(url?: string): Promise<void> {
  if (!isCloudinaryUrl(url)) return;
  const parsed = parseCloudinaryUrl(url!);
  if (!parsed) return;
  await cloudinary.uploader.destroy(parsed.publicId, { resource_type: parsed.resourceType });
}

export type PartnerVideoFolder = "partnerPreviewClips" | "partnerReels";

// Mirrors the local uploads/<folder>/<filename> layout: flat per-type folder, no per-partner nesting.
export async function uploadVideoToCloudinary(
  localFilePath: string,
  filename: string,
  folder: PartnerVideoFolder
): Promise<string> {
  requireEnv("CLOUDINARY_CLOUD_NAME");
  const result = await cloudinary.uploader.upload(localFilePath, {
    public_id: `${folder}/${filename.replace(/\.[^.]+$/, "")}`,
    resource_type: "video",
    overwrite: true,
  });
  return result.secure_url;
}

export function extractCloudinaryVideoId(url: string): string | null {
  const parsed = parseCloudinaryUrl(url);
  return parsed?.resourceType === "video" ? parsed.publicId : null;
}

export async function deleteVideoFromCloudinary(publicId: string): Promise<void> {
  await cloudinary.uploader.destroy(publicId, { resource_type: "video" });
}

// Existing records may still hold a local "/uploads/..." path from before the Cloudinary migration;
// those are already servable as-is once FILE_BASE_URL is prepended, unlike a Cloudinary url which is already absolute.
export function toAbsoluteMediaUrl(url?: string): string | undefined {
  if (!url) return url;
  if (/^https?:\/\//i.test(url)) return url;
  return `${process.env.FILE_BASE_URL || ""}${url}`;
}
