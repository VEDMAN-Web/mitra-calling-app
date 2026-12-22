import sharp from "sharp";
import { HttpError } from "../utils/HttpError";
import { moderationConfig } from "./config";
import { classifyImage, preloadNsfwModel } from "./nsfwModel";
import { extractFrames } from "./videoFrames";
import { videoDecidedAlready, videoRisk } from "./videoRisk";

export type ScanKind = "image" | "video";

export interface ScanResult {
  // "skipped" = not an image/video, moderation disabled, or the checker failed and failOpen is on.
  kind: ScanKind | "skipped";
  score: number;
  flagged: boolean;
}

const SKIPPED: ScanResult = { kind: "skipped", score: 0, flagged: false };

// Runs at most `moderationConfig().concurrency` checks at once; the rest wait in line. A finished check hands its slot
// straight to the next waiter so a new arrival cannot jump the queue.
function createLimiter(max: number) {
  let active = 0;
  const waiting: Array<() => void> = [];
  return async function limit<T>(fn: () => Promise<T>): Promise<T> {
    if (active >= max) await new Promise<void>((resolve) => waiting.push(resolve));
    else active++;
    try {
      return await fn();
    } finally {
      const next = waiting.shift();
      if (next) next();
      else active--;
    }
  };
}

let limiter: ReturnType<typeof createLimiter> | null = null;
function limit<T>(fn: () => Promise<T>): Promise<T> {
  if (!limiter) limiter = createLimiter(moderationConfig().concurrency);
  return limiter(fn);
}

// The client-sent mimetype is not trusted. A real video is always a video; everything else is decided by content: if sharp
// can decode it, it is an image. A file that claims to be an image but cannot be decoded (a video sent as image/jpeg, HEIC)
// is tried as a video so it cannot be used to skip the check. Anything else (pdf, txt, ...) is not media and is skipped.
async function detectKind(file: { path: string; mimetype: string }): Promise<ScanKind | null> {
  if (file.mimetype.startsWith("video/")) return "video";
  try {
    const meta = await sharp(file.path).metadata();
    if (meta.format) return "image";
  } catch {
    // not decodable by sharp
  }
  return file.mimetype.startsWith("image/") ? "video" : null;
}

async function scoreVideo(videoPath: string, threshold: number, minFrames: number): Promise<number> {
  const frames = await extractFrames(videoPath);
  try {
    const scores: number[] = [];
    for (const frame of frames.files) {
      scores.push(await classifyImage(frame));
      if (videoDecidedAlready(scores, minFrames, threshold)) break; // already over the line, no need to look at the rest
    }
    return videoRisk(scores, frames.files.length, minFrames, threshold);
  } finally {
    await frames.cleanup();
  }
}

// Checks one uploaded file that is already on local disk. Never throws for "explicit content" (it returns flagged);
// throws HttpError 503 only when the checker is broken and MODERATION_FAIL_OPEN=false.
export async function scanUploadedFile(file: { path: string; mimetype: string }): Promise<ScanResult> {
  const cfg = moderationConfig();
  if (!cfg.enabled) return SKIPPED;

  const kind = await detectKind(file);
  if (!kind) return SKIPPED;

  try {
    const threshold = kind === "video" ? cfg.videoThreshold : cfg.threshold;
    const score = await limit(() => (kind === "video" ? scoreVideo(file.path, threshold, cfg.videoMinFrames) : classifyImage(file.path)));
    return { kind, score, flagged: score >= threshold };
  } catch (err) {
    console.error(`[moderation] ${kind} check failed:`, err instanceof Error ? err.message : err);
    if (cfg.failOpen) return SKIPPED;
    throw new HttpError(503, "Upload check is temporarily unavailable, please try again");
  }
}

// Called once at startup. Does not block the server from starting; it only loads the model early and reports in the log
// whether upload checking is on, so a missing model file is noticed at deploy time and not on the first upload.
export function logModerationStatus(): void {
  const cfg = moderationConfig();
  if (!cfg.enabled) {
    console.log("Upload moderation is off (MODERATION_ENABLED=false)");
    return;
  }
  preloadNsfwModel()
    .then(() =>
      console.log(
        `Upload moderation ready (image threshold ${cfg.threshold}, video threshold ${cfg.videoThreshold}, ${cfg.concurrency} check(s) at a time, admin uploads ${cfg.scanAdmin ? "scanned" : "not scanned"})`
      )
    )
    .catch((err) =>
      console.error(
        `Upload moderation model failed to load, uploads will ${cfg.failOpen ? "NOT be checked" : "be rejected"}:`,
        err instanceof Error ? err.message : err
      )
    );
}
