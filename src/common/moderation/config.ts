import os from "os";
import path from "path";
import { getModerationOverrides } from "./overrides";

// Self-hosted upload moderation. Everything here is read at call time (not import time) so it can be tuned from .env
// without code changes and overridden in tests. No external service, key or quota is involved.

function envNumber(name: string, fallback: number): number {
  const raw = process.env[name];
  if (raw === undefined || raw.trim() === "") return fallback;
  const n = Number(raw);
  return Number.isFinite(n) ? n : fallback;
}

// Defaults that fit the machine, so a small server stays calm and a bigger one is used better. Measured on a 4-core PC:
// 1 thread = 2.8 s per image, 2 threads = 1.4 s, 4 threads + 2 checks at once = 1.2 s per image. Extra checks at the same
// time do NOT help while the model has only 1 thread (they share it), so threads and concurrency are raised together.
// Half of the cores go to the model, so the rest of the API keeps answering while a check runs.
function cpuCores(): number {
  return Math.max(1, typeof os.availableParallelism === "function" ? os.availableParallelism() : os.cpus().length);
}
const AUTO_THREADS = Math.max(1, Math.floor(cpuCores() / 2));
const AUTO_CONCURRENCY = cpuCores() >= 4 ? 2 : 1;

// src/common/moderation and dist/common/moderation are both three levels below the project root.
const PROJECT_ROOT = path.resolve(__dirname, "..", "..", "..");

// What .env / the built-in defaults say, before any admin-panel override is applied.
export function moderationEnvDefaults() {
  const threshold = envNumber("MODERATION_THRESHOLD", 0.8);
  return {
    enabled: process.env.MODERATION_ENABLED !== "false",
    threshold,
    videoThreshold: envNumber("MODERATION_VIDEO_THRESHOLD", threshold),
    scanAdmin: process.env.MODERATION_SCAN_ADMIN === "true",
  };
}

export function moderationConfig() {
  const env = moderationEnvDefaults();
  const admin = getModerationOverrides(); // set from the admin panel, wins over .env
  return {
    // Set MODERATION_ENABLED=false to switch the whole feature off.
    enabled: admin.enabled ?? env.enabled,
    // Risk (0-1) at or above which an image is rejected. Risk = P(medium) + P(high) from the 4-level model
    // (neutral < low < medium < high). 0.8 rejects explicit and very revealing images, and lets swimwear / normal selfies
    // through. Lower = stricter.
    threshold: admin.threshold ?? env.threshold,
    // Same for videos: a video is rejected when enough checked frames reach it (see videoMinFrames below). If the admin set only the image limit, videos follow it.
    videoThreshold: admin.videoThreshold ?? admin.threshold ?? env.videoThreshold,
    // Videos: how many frames must reach the limit before the video is rejected (a frame at 97%+ is enough on its own).
    // 1 = reject on a single frame. Default 2 keeps one odd frame from rejecting a normal video.
    videoMinFrames: Math.max(1, Math.floor(envNumber("MODERATION_VIDEO_MIN_FRAMES", 2))),
    // true: if the checker itself breaks (model/ffmpeg problem), let the upload through and log it. false: reject with 503.
    failOpen: process.env.MODERATION_FAIL_OPEN !== "false",
    // Checks running at the same time; extra uploads wait in line. Default: 2 on a server with 4+ cores, otherwise 1.
    concurrency: Math.max(1, Math.floor(envNumber("MODERATION_CONCURRENCY", AUTO_CONCURRENCY))),
    // Videos wait in their own line, so a photo never waits behind a video. Only this many videos are checked at once.
    videoConcurrency: Math.max(1, Math.floor(envNumber("MODERATION_VIDEO_CONCURRENCY", 1))),
    // How many uploads may wait in each line. A new upload past this is refused at once with 429 "server busy, try again"
    // instead of waiting minutes. (6 videos waiting is about 2 minutes of checking.)
    maxQueueImages: Math.max(0, Math.floor(envNumber("MODERATION_MAX_QUEUE_IMAGES", 40))),
    maxQueueVideos: Math.max(0, Math.floor(envNumber("MODERATION_MAX_QUEUE_VIDEOS", 6))),
    // CPU threads the model may use (shared by all checks running at once). Default: half of the cores, at least 1.
    // This model needs about 2.8 s per image on 1 thread. Threads are what makes one check faster.
    threads: Math.max(1, Math.floor(envNumber("MODERATION_THREADS", AUTO_THREADS))),
    // Videos: at most this many frames are checked, spread over the whole video.
    maxFrames: Math.max(1, Math.floor(envNumber("MODERATION_MAX_FRAMES", 8))),
    // Videos: never sample more often than one frame per this many seconds.
    minFrameIntervalSec: Math.max(0.5, envNumber("MODERATION_MIN_FRAME_INTERVAL_SEC", 2)),
    ffmpegTimeoutMs: Math.max(5000, Math.floor(envNumber("MODERATION_FFMPEG_TIMEOUT_MS", 90000))),
    // Admin panel uploads are trusted by default; MODERATION_SCAN_ADMIN=true (or the admin panel switch) scans them too.
    scanAdmin: admin.scanAdmin ?? env.scanAdmin,
    modelPath: process.env.MODERATION_MODEL_PATH || path.join(PROJECT_ROOT, "assets", "nsfw", "nsfw-eva02-448-int8.onnx"),
    // Optional: use a system ffmpeg instead of the one bundled by the ffmpeg-static package.
    ffmpegPathOverride: process.env.FFMPEG_PATH || "",
  };
}
