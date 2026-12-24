import sharp from "sharp";
import { HttpError } from "../utils/HttpError";
import { moderationConfig } from "./config";
import { classifyImage, preloadNsfwModel } from "./nsfwModel";
import { createLimiter } from "./limiter";
import { cachedScore, hashFile, rememberScore } from "./scoreCache";
import { openVideoFrames } from "./videoFrames";
import { videoDecidedAlready, videoRisk } from "./videoRisk";

export type ScanKind = "image" | "video";

export interface ScanResult {
  // "skipped" = not an image/video, moderation disabled, or the checker failed and failOpen is on.
  kind: ScanKind | "skipped";
  score: number;
  flagged: boolean;
}

const SKIPPED: ScanResult = { kind: "skipped", score: 0, flagged: false };

// Photos and videos wait in separate lines, so a photo (a second or two) never waits behind a video (about 15-20 s).
// A line that is already full refuses new uploads with 429 so people get a quick "try again" and the server stays healthy.
let imageLane: ReturnType<typeof createLimiter> | null = null;
let videoLane: ReturnType<typeof createLimiter> | null = null;
function limit<T>(kind: ScanKind, fn: () => Promise<T>): Promise<T> {
  const cfg = moderationConfig();
  if (kind === "video") {
    videoLane ??= createLimiter(cfg.videoConcurrency, cfg.maxQueueVideos, () => busyError(60));
    return videoLane(fn);
  }
  imageLane ??= createLimiter(cfg.concurrency, cfg.maxQueueImages, () => busyError(20));
  return imageLane(fn);
}

function busyError(retryAfterSec: number): HttpError {
  return new HttpError(429, "The server is busy checking other uploads. Please try again in a minute.", retryAfterSec);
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

// While the model looks at one frame, ffmpeg already cuts the next one. Stops as soon as the video is decided.
async function scoreVideo(videoPath: string, threshold: number, minFrames: number): Promise<number> {
  const frames = await openVideoFrames(videoPath);
  let pending: Promise<string | null> = Promise.resolve(null);
  try {
    const scores: number[] = [];
    pending = frames.get(0);
    for (let i = 0; i < frames.count; i++) {
      const file = await pending;
      pending = i + 1 < frames.count ? frames.get(i + 1) : Promise.resolve(null);
      if (!file) continue;
      scores.push(await classifyImage(file));
      if (videoDecidedAlready(scores, minFrames, threshold)) break; // already over the line, no need to look at the rest
    }
    if (scores.length === 0) throw new Error(`no frames could be read from video: ${frames.lastError() || "ffmpeg time budget used up"}`);
    return videoRisk(scores, scores.length, minFrames, threshold);
  } finally {
    await pending.catch(() => {});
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
    // The same file content with the same settings always gives the same score, so it is not worked out twice.
    const key = `${kind}:${await hashFile(file.path)}:${kind === "video" ? `${threshold}:${cfg.videoMinFrames}:${cfg.maxFrames}` : ""}`;
    let score = cachedScore(key);
    if (score === undefined) {
      score = await limit(kind, () => (kind === "video" ? scoreVideo(file.path, threshold, cfg.videoMinFrames) : classifyImage(file.path)));
      rememberScore(key, score);
    }
    return { kind, score, flagged: score >= threshold };
  } catch (err) {
    if (err instanceof HttpError && err.status === 429) throw err; // line is full: ask the user to retry, do not let the upload through unchecked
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
        `Upload moderation ready (image threshold ${cfg.threshold}, video threshold ${cfg.videoThreshold}, ${cfg.concurrency} image + ${cfg.videoConcurrency} video check(s) at a time, admin uploads ${cfg.scanAdmin ? "scanned" : "not scanned"})`
      )
    )
    .catch((err) =>
      console.error(
        `Upload moderation model failed to load, uploads will ${cfg.failOpen ? "NOT be checked" : "be rejected"}:`,
        err instanceof Error ? err.message : err
      )
    );
}
