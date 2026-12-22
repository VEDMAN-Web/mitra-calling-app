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

export interface ExtractedFrames {
  files: string[];
  cleanup: () => Promise<void>;
}

// Per-frame cap so one stuck seek cannot eat the whole budget.
const PER_FRAME_TIMEOUT_MS = 30000;

// Pulls up to `maxFrames` JPEG frames spread evenly over the video into a temp folder. Caller must call cleanup().
// Each frame is fetched with its own fast seek (`-ss` before `-i`) instead of decoding the whole file, so a long or
// large video costs about the same as a short one. MODERATION_FFMPEG_TIMEOUT_MS is the budget for the whole video.
export async function extractFrames(videoPath: string): Promise<ExtractedFrames> {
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

    const files: string[] = [];
    let lastError = "";
    for (let i = 0; i < times.length; i++) {
      const remaining = deadline - Date.now();
      if (remaining <= 0) break;
      const out = path.join(dir, `f_${String(i).padStart(3, "0")}.jpg`);
      const res = await run(
        ["-hide_banner", "-loglevel", "error", "-threads", "1", "-ss", times[i].toFixed(3), "-i", videoPath, "-an", "-sn", "-dn", "-frames:v", "1", "-q:v", "3", "-y", out],
        Math.min(PER_FRAME_TIMEOUT_MS, remaining)
      ).catch((err: Error) => ({ stdout: "", stderr: err.message, code: -1 as number | null }));
      if (fs.existsSync(out)) files.push(out);
      else lastError = res.stderr.trim().slice(0, 200);
    }
    if (files.length === 0) throw new Error(`no frames could be read from video: ${lastError || "ffmpeg time budget used up"}`);
    return { files, cleanup };
  } catch (err) {
    await cleanup();
    throw err;
  }
}
