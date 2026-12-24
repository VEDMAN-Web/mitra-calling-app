import sharp from "sharp";
import { HttpError } from "../utils/HttpError";
import { moderationConfig } from "./config";
import { classifyImage, preloadNsfwModel } from "./nsfwModel";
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
      score = await limit(() => (kind === "video" ? scoreVideo(file.path, threshold, cfg.videoMinFrames) : classifyImage(file.path)));
      rememberScore(key, score);
    }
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
