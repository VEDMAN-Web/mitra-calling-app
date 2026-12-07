import fs from "fs";
import { HttpError } from "./HttpError";

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new HttpError(500, `${name} is not configured`);
  return value;
}

function storageUrl(remotePath: string): string {
  const host = requireEnv("BUNNY_STORAGE_HOST").replace(/\/$/, "");
  const zone = requireEnv("BUNNY_STORAGE_ZONE");
  return `${host}/${zone}/${remotePath}`;
}

export function bunnyCdnUrl(remotePath: string): string {
  const cdnUrl = requireEnv("BUNNY_CDN_URL").replace(/\/$/, "");
  return `${cdnUrl}/${remotePath}`;
}

export async function uploadToBunny(localFilePath: string, remotePath: string, mimeType: string): Promise<string> {
  const buffer = await fs.promises.readFile(localFilePath);
  const res = await fetch(storageUrl(remotePath), {
    method: "PUT",
    headers: { AccessKey: requireEnv("BUNNY_STORAGE_PASSWORD"), "Content-Type": mimeType },
    body: buffer,
  });
  if (!res.ok) throw new HttpError(502, `Bunny upload failed (${res.status}): ${await res.text()}`);
  return bunnyCdnUrl(remotePath);
}

export function isBunnyUrl(url?: string): boolean {
  if (!url) return false;
  const cdnUrl = (process.env.BUNNY_CDN_URL || "").replace(/\/$/, "");
  return !!cdnUrl && url.startsWith(cdnUrl);
}

export async function deleteFromBunny(url?: string): Promise<void> {
  if (!isBunnyUrl(url)) return;
  const cdnUrl = (process.env.BUNNY_CDN_URL || "").replace(/\/$/, "");
  const remotePath = url!.slice(cdnUrl.length).replace(/^\//, "");
  const res = await fetch(storageUrl(remotePath), {
    method: "DELETE",
    headers: { AccessKey: requireEnv("BUNNY_STORAGE_PASSWORD") },
  });
  if (!res.ok && res.status !== 404) throw new HttpError(502, `Bunny delete failed (${res.status}): ${await res.text()}`);
}

// Existing records may still hold a local "/uploads/..." path from before the Bunny migration;
// those are already servable as-is once FILE_BASE_URL is prepended, unlike a Bunny CDN url which is already absolute.
export function toAbsoluteMediaUrl(url?: string): string | undefined {
  if (!url) return url;
  if (/^https?:\/\//i.test(url)) return url;
  return `${process.env.FILE_BASE_URL || ""}${url}`;
}
