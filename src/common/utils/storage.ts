import fs from "fs";
import os from "os";
import path from "path";
import net from "net";
import dns from "dns/promises";
import { Readable, Transform } from "stream";
import { pipeline } from "stream/promises";
import { S3Client, PutObjectCommand, DeleteObjectCommand, ListObjectsV2Command } from "@aws-sdk/client-s3";
import { HttpError } from "./HttpError";

// Media (images + partner videos) lives in a Cloudflare R2 bucket. R2 speaks the S3 API, and the bucket is served
// publicly at R2_PUBLIC_URL, so the url stored in the DB is simply `${R2_PUBLIC_URL}/${key}`.

export type PartnerVideoFolder = "partnerPreviewClips" | "partnerReels";

const MIME_BY_EXT: Record<string, string> = {
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  png: "image/png",
  webp: "image/webp",
  gif: "image/gif",
  avif: "image/avif",
  heic: "image/heic",
  mp4: "video/mp4",
  m4v: "video/x-m4v",
  mov: "video/quicktime",
  webm: "video/webm",
  mkv: "video/x-matroska",
  "3gp": "video/3gpp",
};
const EXT_BY_MIME: Record<string, string> = {
  "image/jpeg": "jpg",
  "image/png": "png",
  "image/webp": "webp",
  "image/gif": "gif",
  "image/avif": "avif",
  "image/heic": "heic",
  "video/mp4": "mp4",
  "video/x-m4v": "m4v",
  "video/quicktime": "mov",
  "video/webm": "webm",
  "video/x-matroska": "mkv",
  "video/3gpp": "3gp",
};

const MAX_REMOTE_IMAGE_BYTES = 10 * 1024 * 1024;
const MAX_REMOTE_VIDEO_BYTES = 200 * 1024 * 1024;
const MAX_REDIRECTS = 3;

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new HttpError(500, `${name} is not configured`);
  return value;
}

function publicBase(): string {
  return requireEnv("R2_PUBLIC_URL").replace(/\/+$/, "");
}

let client: S3Client | undefined;
function getClient(): S3Client {
  if (!client) {
    client = new S3Client({
      region: "auto",
      endpoint: `https://${requireEnv("R2_ACCOUNT_ID")}.r2.cloudflarestorage.com`,
      credentials: { accessKeyId: requireEnv("R2_ACCESS_KEY_ID"), secretAccessKey: requireEnv("R2_SECRET_ACCESS_KEY") },
      // R2 doesn't need the SDK's default CRC32 trailer, and it breaks streamed bodies.
      requestChecksumCalculation: "WHEN_REQUIRED",
    });
  }
  return client;
}

function extOf(p: string): string {
  return path.extname(p.split("?")[0]).slice(1).toLowerCase();
}

function hasExt(key: string): boolean {
  return /\.[a-z0-9]{2,5}$/i.test(key);
}

export function urlForKey(key: string): string {
  return `${publicBase()}/${key.split("/").map(encodeURIComponent).join("/")}`;
}

// Object key behind one of our public urls, or null when the url is not ours (local /uploads path, external link, legacy host).
export function keyFromStorageUrl(url?: string): string | null {
  if (!url || !process.env.R2_PUBLIC_URL) return null;
  const prefix = `${publicBase()}/`;
  if (!url.startsWith(prefix)) return null;
  const rest = url.slice(prefix.length).split(/[?#]/)[0];
  if (!rest) return null;
  try {
    return rest.split("/").map(decodeURIComponent).join("/");
  } catch {
    return null;
  }
}

export function isStorageUrl(url?: string): boolean {
  return keyFromStorageUrl(url) !== null;
}

// ---- remote sources (CSV import passes plain http(s) links) ----

export function isPrivateAddress(address: string): boolean {
  const family = net.isIP(address);
  if (family === 4) {
    const [a, b] = address.split(".").map(Number);
    return (
      a === 0 ||
      a === 10 ||
      a === 127 ||
      (a === 100 && b >= 64 && b <= 127) ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && b === 168) ||
      a >= 224
    );
  }
  if (family === 6) {
    const lower = address.toLowerCase();
    const mapped = lower.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/);
    if (mapped) return isPrivateAddress(mapped[1]);
    return lower === "::" || lower === "::1" || /^f[cd]/.test(lower) || /^fe[89ab]/.test(lower);
  }
  return true;
}

async function assertPublicUrl(raw: string): Promise<URL> {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    throw new HttpError(400, `Invalid media url: ${raw}`);
  }
  if (url.protocol !== "http:" && url.protocol !== "https:") throw new HttpError(400, `Unsupported media url: ${raw}`);
  const host = url.hostname.replace(/^\[|\]$/g, "");
  const addresses = net.isIP(host) ? [{ address: host }] : await dns.lookup(host, { all: true }).catch(() => []);
  if (!addresses.length || addresses.some((a) => isPrivateAddress(a.address))) {
    throw new HttpError(400, `Media url is not reachable: ${raw}`);
  }
  return url;
}

async function downloadToTemp(sourceUrl: string): Promise<{ file: string; contentType: string }> {
  let url = await assertPublicUrl(sourceUrl);
  let res = await fetch(url, { redirect: "manual" });
  for (let hop = 0; res.status >= 300 && res.status < 400 && res.headers.get("location"); hop++) {
    if (hop >= MAX_REDIRECTS) throw new HttpError(400, `Too many redirects: ${sourceUrl}`);
    url = await assertPublicUrl(new URL(res.headers.get("location")!, url).toString());
    res = await fetch(url, { redirect: "manual" });
  }
  if (!res.ok || !res.body) throw new HttpError(400, `Could not download media (${res.status}): ${sourceUrl}`);

  const contentType = (res.headers.get("content-type") || "").split(";")[0].trim().toLowerCase();
  const isImage = contentType.startsWith("image/");
  if (!isImage && !contentType.startsWith("video/")) throw new HttpError(400, `Media url is not an image or video: ${sourceUrl}`);
  const limit = isImage ? MAX_REMOTE_IMAGE_BYTES : MAX_REMOTE_VIDEO_BYTES;

  const file = path.join(os.tmpdir(), `mitra-dl-${Date.now()}-${Math.round(Math.random() * 1e9)}`);
  let received = 0;
  const counter = new Transform({
    transform(chunk, _enc, cb) {
      received += chunk.length;
      cb(received > limit ? new HttpError(400, `Media is too large: ${sourceUrl}`) : null, chunk);
    },
  });
  try {
    await pipeline(Readable.fromWeb(res.body as never), counter, fs.createWriteStream(file));
  } catch (err) {
    await fs.promises.unlink(file).catch(() => {});
    throw err;
  }
  return { file, contentType };
}

// ---- upload / delete ----

async function putFile(file: string, key: string, contentType: string): Promise<string> {
  const { size } = await fs.promises.stat(file);
  const body = fs.createReadStream(file);
  try {
    await getClient().send(
      new PutObjectCommand({
        Bucket: requireEnv("R2_BUCKET"),
        Key: key,
        Body: body,
        ContentLength: size,
        ContentType: contentType,
        CacheControl: "public, max-age=31536000, immutable",
      })
    );
  } finally {
    body.destroy();
  }
  return urlForKey(key);
}

// `source` is a local file path or an http(s) url. `key` is the object key; when it has no extension one is added
// (from the source file, or from the content-type of a downloaded url).
export async function uploadToStorage(source: string, key: string): Promise<string> {
  requireEnv("R2_PUBLIC_URL");
  if (/^https?:\/\//i.test(source)) {
    const { file, contentType } = await downloadToTemp(source);
    try {
      const ext = EXT_BY_MIME[contentType] ?? extOf(source);
      return await putFile(file, hasExt(key) || !ext ? key : `${key}.${ext}`, contentType);
    } finally {
      await fs.promises.unlink(file).catch(() => {});
    }
  }
  const ext = hasExt(key) ? extOf(key) : extOf(source);
  const finalKey = hasExt(key) || !ext ? key : `${key}.${ext}`;
  return putFile(source, finalKey, MIME_BY_EXT[ext] ?? "application/octet-stream");
}

// Mirrors the local uploads/<folder>/<filename> layout: flat per-type folder, no per-partner nesting.
export function uploadVideoToStorage(source: string, filename: string, folder: PartnerVideoFolder): Promise<string> {
  return uploadToStorage(source, `${folder}/${filename}`);
}

// For admin-supplied links (CSV import): only http(s) is accepted, so a cell can never make the server read one of its own files.
export interface UploadFromUrlOptions {
  compressVideo?: boolean;
  optimizeImage?: boolean;
}

function replaceExt(key: string, newExt: string): string {
  return hasExt(key) ? key.replace(/\.[a-z0-9]{2,5}$/i, `.${newExt}`) : `${key}.${newExt}`;
}

export async function uploadFromUrl(
  sourceUrl: string,
  key: string,
  options?: UploadFromUrlOptions
): Promise<string> {
  if (!/^https?:\/\//i.test(sourceUrl)) throw new HttpError(400, `Media must be an http(s) url: ${sourceUrl}`);
  if (!options?.compressVideo && !options?.optimizeImage) {
    return uploadToStorage(sourceUrl, key);
  }

  requireEnv("R2_PUBLIC_URL");
  const { file, contentType } = await downloadToTemp(sourceUrl);
  const isImage = contentType.startsWith("image/");
  const isVideo = contentType.startsWith("video/");
  let tempOut: string | null = null;

  try {
    const origStat = await fs.promises.stat(file);
    let uploadPath = file;
    let finalType = contentType;
    const origExt = EXT_BY_MIME[contentType] ?? extOf(sourceUrl);
    let finalKey = origExt ? replaceExt(key, origExt) : key;

    if (isVideo && options.compressVideo) {
      tempOut = `${file}-hq2.mp4`;
      try {
        const { compressVideoFullLength, probeVideoMeta } = await import("./videoCompress");
        const meta = await probeVideoMeta(file);
        await compressVideoFullLength(file, tempOut, { durationSeconds: meta.durationSeconds });
        const compStat = await fs.promises.stat(tempOut);
        if (compStat.size > 0 && compStat.size < origStat.size) {
          uploadPath = tempOut;
          finalType = "video/mp4";
          finalKey = replaceExt(key, "mp4");
        }
      } catch (err) {
        console.warn(`[storage] Video compression failed for ${sourceUrl}, uploading original:`, err instanceof Error ? err.message : err);
      }
    } else if (isImage && options.optimizeImage) {
      tempOut = `${file}-opt.jpg`;
      try {
        const { default: sharp } = await import("sharp");
        await sharp(file)
          .rotate()
          .resize({ width: 1280, height: 1600, fit: "inside", withoutEnlargement: true })
          .jpeg({ quality: 82, mozjpeg: true })
          .toFile(tempOut);
        const optStat = await fs.promises.stat(tempOut);
        if (optStat.size > 0 && optStat.size < origStat.size) {
          uploadPath = tempOut;
          finalType = "image/jpeg";
          finalKey = replaceExt(key, "jpg");
        }
      } catch (err) {
        console.warn(`[storage] Image optimization failed for ${sourceUrl}, uploading original:`, err instanceof Error ? err.message : err);
      }
    }

    return await putFile(uploadPath, finalKey, finalType);
  } finally {
    await fs.promises.unlink(file).catch(() => {});
    if (tempOut) await fs.promises.unlink(tempOut).catch(() => {});
  }
}

// No-op for anything that is not one of our storage urls (local /uploads paths, external links).
export async function deleteFromStorage(url?: string): Promise<void> {
  const key = keyFromStorageUrl(url);
  if (!key) return;
  await getClient().send(new DeleteObjectCommand({ Bucket: requireEnv("R2_BUCKET"), Key: key }));
}

// ---- usage ----

export interface StorageUsage {
  usedBytes: number;
  fileCount: number;
  // Top-level folders (partnerPreviewClips, partners, ...), biggest first.
  folders: { name: string; files: number; bytes: number }[];
  updatedAt: Date;
}

// Listing the bucket costs one request per 1000 files, so a fresh answer is reused for a few minutes.
const USAGE_CACHE_MS = 5 * 60 * 1000;
let cachedUsage: StorageUsage | undefined;

export async function getStorageUsage(): Promise<StorageUsage> {
  if (cachedUsage && Date.now() - cachedUsage.updatedAt.getTime() < USAGE_CACHE_MS) return cachedUsage;

  const byFolder = new Map<string, { files: number; bytes: number }>();
  let usedBytes = 0;
  let fileCount = 0;
  let token: string | undefined;
  do {
    const page = await getClient().send(
      new ListObjectsV2Command({ Bucket: requireEnv("R2_BUCKET"), ContinuationToken: token })
    );
    for (const object of page.Contents ?? []) {
      const size = object.Size ?? 0;
      const folder = object.Key?.includes("/") ? object.Key.split("/")[0] : "(other)";
      const entry = byFolder.get(folder) ?? { files: 0, bytes: 0 };
      entry.files += 1;
      entry.bytes += size;
      byFolder.set(folder, entry);
      usedBytes += size;
      fileCount += 1;
    }
    token = page.IsTruncated ? page.NextContinuationToken : undefined;
  } while (token);

  cachedUsage = {
    usedBytes,
    fileCount,
    folders: [...byFolder].map(([name, v]) => ({ name, ...v })).sort((a, b) => b.bytes - a.bytes),
    updatedAt: new Date(),
  };
  return cachedUsage;
}

// Existing records may still hold a local "/uploads/..." path from before media moved to cloud storage;
// those are already servable as-is once FILE_BASE_URL is prepended, unlike a storage url which is already absolute.
export function toAbsoluteMediaUrl(url?: string): string | undefined {
  if (!url) return url;
  if (/^https?:\/\//i.test(url)) return url;
  return `${process.env.FILE_BASE_URL || ""}${url}`;
}
