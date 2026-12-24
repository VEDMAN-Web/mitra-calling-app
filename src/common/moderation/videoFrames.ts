import { execFile } from "child_process";
import fs from "fs";
import os from "os";
import path from "path";
import ffmpegStaticPath from "ffmpeg-static";
import { moderationConfig } from "./config";

function ffmpegBinary(): string {
  const cfg = moderationConfig();
  const bin = cfg.ffmpegPathOverride || ffmpegStaticPath;
  if (!bin) throw new Error("ffmpeg binary not available (install ffmpeg-static or set FFMPEG_PATH)");
  return bin;
}

function run(args: string[], timeoutMs: number): Promise<{ stdout: string; stderr: string; code: number | null }> {
  return new Promise((resolve, reject) => {
    execFile(ffmpegBinary(), args, { timeout: timeoutMs, windowsHide: true, maxBuffer: 8 * 1024 * 1024 }, (err, stdout, stderr) => {
      const e = err as (NodeJS.ErrnoException & { killed?: boolean; code?: number | string }) | null;
      if (e && (e.killed || typeof e.code === "string")) {
        reject(new Error(e.killed ? "ffmpeg timed out" : `ffmpeg failed to start: ${e.message}`));
        return;
      }
      resolve({ stdout, stderr, code: e ? (typeof e.code === "number" ? e.code : null) : 0 });
    });
  });
}

// `ffmpeg -i file` always exits non-zero without an output, but prints the duration to stderr.
async function probeDurationSec(file: string, timeoutMs: number): Promise<number | null> {
  const { stderr } = await run(["-hide_banner", "-i", file], timeoutMs);
  const m = /Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)/.exec(stderr);
  if (!m) return null;
  const sec = Number(m[1]) * 3600 + Number(m[2]) * 60 + Number(m[3]);
  return Number.isFinite(sec) && sec > 0 ? sec : null;
}

// A video whose frames are pulled one at a time, so the next frame can be cut while the model looks at the current one,
// and a video that is already decided does not cost the remaining frames.
export interface FrameSource {
  // How many frames are planned (some can still fail to be read).
  count: number;
  // Cuts frame i (memoised). Resolves to the JPEG path, or null if it could not be read. Never rejects.
  get(i: number): Promise<string | null>;
  lastError(): string;
  cleanup: () => Promise<void>;
}

export interface ExtractedFrames {
  files: string[];
  cleanup: () => Promise<void>;
}

// Per-frame cap so one stuck seek cannot eat the whole budget.
const PER_FRAME_TIMEOUT_MS = 30000;

// Each frame is fetched with its own fast seek (`-ss` before `-i`) instead of decoding the whole file, so a long or
// large video costs about the same as a short one. MODERATION_FFMPEG_TIMEOUT_MS is the budget for the whole video.
export async function openVideoFrames(videoPath: string): Promise<FrameSource> {
  const cfg = moderationConfig();
  const dir = await fs.promises.mkdtemp(path.join(os.tmpdir(), "mitra-mod-"));
  const cleanup = async () => {
    await fs.promises.rm(dir, { recursive: true, force: true }).catch(() => {});
  };

  try {
    const deadline = Date.now() + cfg.ffmpegTimeoutMs;
    const duration = await probeDurationSec(videoPath, Math.min(PER_FRAME_TIMEOUT_MS, cfg.ffmpegTimeoutMs));

    let times: number[];
    if (duration) {
      const count = Math.max(1, Math.min(cfg.maxFrames, Math.ceil(duration / cfg.minFrameIntervalSec)));
      times = Array.from({ length: count }, (_, i) => ((i + 0.5) * duration) / count); // middle of each equal slice
    } else {
      times = Array.from({ length: cfg.maxFrames }, (_, i) => i * 3); // unknown length: first minute
    }

    let lastError = "";
    const cache = new Map<number, Promise<string | null>>();
    const cut = async (i: number): Promise<string | null> => {
      const remaining = deadline - Date.now();
      if (remaining <= 0) return null;
      const out = path.join(dir, `f_${String(i).padStart(3, "0")}.jpg`);
      const res = await run(
        ["-hide_banner", "-loglevel", "error", "-threads", "1", "-ss", times[i].toFixed(3), "-i", videoPath, "-an", "-sn", "-dn", "-frames:v", "1", "-q:v", "3", "-y", out],
        Math.min(PER_FRAME_TIMEOUT_MS, remaining)
      ).catch((err: Error) => ({ stdout: "", stderr: err.message, code: -1 as number | null }));
      if (fs.existsSync(out)) return out;
      lastError = res.stderr.trim().slice(0, 200);
      return null;
    };

    return {
      count: times.length,
      get: (i) => {
        if (!cache.has(i)) cache.set(i, cut(i).catch(() => null));
        return cache.get(i)!;
      },
      lastError: () => lastError,
      cleanup: async () => {
        await Promise.all([...cache.values()]); // let a frame that is still being cut finish before its folder goes
        await cleanup();
      },
    };
  } catch (err) {
    await cleanup();
    throw err;
  }
}

// Pulls up to `maxFrames` JPEG frames spread evenly over the video into a temp folder. Caller must call cleanup().
export async function extractFrames(videoPath: string): Promise<ExtractedFrames> {
  const src = await openVideoFrames(videoPath);
  try {
    const files: string[] = [];
    for (let i = 0; i < src.count; i++) {
      const f = await src.get(i);
      if (f) files.push(f);
    }
    if (files.length === 0) throw new Error(`no frames could be read from video: ${src.lastError() || "ffmpeg time budget used up"}`);
    return { files, cleanup: src.cleanup };
  } catch (err) {
    await src.cleanup();
    throw err;
  }
}
