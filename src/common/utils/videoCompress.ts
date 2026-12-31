import fs from "fs";
import path from "path";
import crypto from "crypto";
import { ChildProcess, spawn } from "child_process";
import ffmpegPath from "ffmpeg-static";

export type StagedMediaKind = "video" | "preview" | "reel";

export interface VideoMeta {
  durationSeconds: number | null;
  width: number | null;
  height: number | null;
}

export interface StagedMediaRecord {
  token: string;
  filePath: string;
  kind: StagedMediaKind;
  originalName: string;
  originalBytes: number;
  finalBytes: number;
  savedPercent: number;
  wasCompressed: boolean;
  durationSeconds: number | null;
  width: number | null;
  height: number | null;
  isPortrait: boolean | null;
  createdAt: number;
  mimeType: string;
}

const STAGED_DIR = path.join(process.cwd(), "uploads", "stagedMedia");
const STAGED_TTL_MS = 30 * 60 * 1000; // 30 minutes
const stagedStore = new Map<string, StagedMediaRecord>();

fs.mkdirSync(STAGED_DIR, { recursive: true });

export function getStagedDir(): string {
  fs.mkdirSync(STAGED_DIR, { recursive: true });
  return STAGED_DIR;
}

function parseDurationSeconds(stderr: string): number | null {
  const m = stderr.match(/Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)/i);
  if (!m) return null;
  const seconds = Number(m[1]) * 3600 + Number(m[2]) * 60 + Number(m[3]);
  return Number.isFinite(seconds) ? Math.round(seconds * 10) / 10 : null;
}

function parseDimensions(stderr: string): { width: number | null; height: number | null } {
  // Match video stream resolution like ", 1080x1920" or " 720x1280 "
  const videoLine = stderr
    .split(/\r?\n/)
    .find((line) => /Stream\s+#\d+:\d+.*Video:/i.test(line));
  if (!videoLine) return { width: null, height: null };
  const m = videoLine.match(/,\s*(\d{2,5})x(\d{2,5})(?:[\s,]|$)/);
  if (!m) return { width: null, height: null };
  return { width: Number(m[1]), height: Number(m[2]) };
}

export function probeVideoMeta(filePath: string): Promise<VideoMeta> {
  if (!ffmpegPath) return Promise.resolve({ durationSeconds: null, width: null, height: null });
  return new Promise((resolve) => {
    const proc = spawn(ffmpegPath as string, ["-hide_banner", "-i", filePath], {
      stdio: ["ignore", "ignore", "pipe"],
    });
    let stderr = "";
    proc.stderr.on("data", (chunk: Buffer) => {
      stderr += chunk.toString();
    });
    proc.on("error", () => resolve({ durationSeconds: null, width: null, height: null }));
    proc.on("close", () => {
      const { width, height } = parseDimensions(stderr);
      resolve({
        durationSeconds: parseDurationSeconds(stderr),
        width,
        height,
      });
    });
  });
}

// Full-length FAST compression (NO 59s cut): max 720x1280 keeping aspect ratio, 24fps, veryfast CRF 28, H.264 + AAC + faststart.
// Skipping heavy hqdn3d + using veryfast gives ~5-6x faster encoding on 4K videos with nearly identical clarity & size.
export function compressVideoFullLength(
  inputPath: string,
  outputPath: string,
  options?: {
    durationSeconds?: number | null;
    onProgress?: (pct: number) => void;
    onSpawn?: (proc: ChildProcess) => void;
  }
): Promise<void> {
  if (!ffmpegPath) {
    return Promise.reject(new Error("ffmpeg-static binary path not found"));
  }
  const vf = [
    "scale='min(720,iw)':'min(1280,ih)':force_original_aspect_ratio=decrease:flags=fast_bilinear",
    "scale=trunc(iw/2)*2:trunc(ih/2)*2",
  ].join(",");

  const args = [
    "-y",
    "-i", inputPath,
    "-vf", vf,
    "-r", "24",
    "-c:v", "libx264",
    "-preset", "veryfast",
    "-crf", "28",
    "-threads", "0",
    "-pix_fmt", "yuv420p",
    "-c:a", "aac",
    "-b:a", "96k",
    "-ac", "2",
    "-movflags", "+faststart",
    outputPath,
  ];

  const totalSec = options?.durationSeconds ?? null;

  return new Promise((resolve, reject) => {
    const proc = spawn(ffmpegPath as string, args, { stdio: ["ignore", "ignore", "pipe"] });
    options?.onSpawn?.(proc);
    let stderrTail = "";
    proc.stderr.on("data", (chunk: Buffer) => {
      const text = chunk.toString();
      stderrTail = (stderrTail + text).slice(-1500);
      if (totalSec && totalSec > 0 && options?.onProgress) {
        const matches = [...text.matchAll(/time=(\d+):(\d+):(\d+(?:\.\d+)?)/g)];
        const last = matches[matches.length - 1];
        if (last) {
          const curSec = Number(last[1]) * 3600 + Number(last[2]) * 60 + Number(last[3]);
          const pct = Math.max(0, Math.min(99, Math.round((curSec / totalSec) * 100)));
          options.onProgress(pct);
        }
      }
    });
    proc.on("error", reject);
    proc.on("close", (code) => {
      if (code === 0) {
        options?.onProgress?.(100);
        resolve();
      } else {
        reject(new Error(`Video compression failed (exit ${code}): ${stderrTail.trim()}`));
      }
    });
  });
}

export async function purgeExpiredStagedMedia(): Promise<void> {
  const cutoff = Date.now() - STAGED_TTL_MS;
  for (const [token, rec] of stagedStore.entries()) {
    if (rec.createdAt < cutoff) {
      stagedStore.delete(token);
      await fs.promises.unlink(rec.filePath).catch(() => {});
    }
  }
}

export function createStagedToken(): string {
  return crypto.randomBytes(16).toString("hex");
}

export function saveStagedMedia(record: StagedMediaRecord): void {
  stagedStore.set(record.token, record);
}

export function getStagedMedia(token: string): StagedMediaRecord | null {
  const rec = stagedStore.get(token);
  if (!rec) return null;
  if (Date.now() - rec.createdAt > STAGED_TTL_MS) {
    stagedStore.delete(token);
    void fs.promises.unlink(rec.filePath).catch(() => {});
    return null;
  }
  return rec;
}

export async function removeStagedMedia(token: string): Promise<boolean> {
  const rec = stagedStore.get(token);
  if (!rec) return false;
  stagedStore.delete(token);
  await fs.promises.unlink(rec.filePath).catch(() => {});
  return true;
}

export function stagedPublicSummary(rec: StagedMediaRecord) {
  return {
    token: rec.token,
    kind: rec.kind,
    originalName: rec.originalName,
    originalBytes: rec.originalBytes,
    finalBytes: rec.finalBytes,
    originalMb: Math.round((rec.originalBytes / (1024 * 1024)) * 100) / 100,
    finalMb: Math.round((rec.finalBytes / (1024 * 1024)) * 100) / 100,
    savedPercent: rec.savedPercent,
    wasCompressed: rec.wasCompressed,
    durationSeconds: rec.durationSeconds,
    width: rec.width,
    height: rec.height,
    isPortrait: rec.isPortrait,
    previewUrl: `/api/admin/media/staged/${rec.token}`,
    expiresInMinutes: Math.round(STAGED_TTL_MS / 60000),
  };
}

// ---- Chunked upload & async compression jobs (avoids HTTP 413 on Dev Tunnels / Cloudflare / nginx & 504 timeouts) ----

export interface PrepareJobRecord {
  jobId: string;
  tempInputPath: string;
  kind: StagedMediaKind;
  originalName: string;
  totalBytes: number;
  totalChunks: number;
  receivedChunks: Set<number>;
  compress: boolean;
  status: "uploading" | "processing" | "ready" | "error";
  progressPct?: number;
  cancelled?: boolean;
  activeProc?: ChildProcess;
  compressedPath?: string;
  stagedSummary?: ReturnType<typeof stagedPublicSummary> & { maxMb: number; exceedsLimit: boolean };
  error?: string;
  createdAt: number;
}

const jobStore = new Map<string, PrepareJobRecord>();

export function createPrepareJob(params: {
  kind: StagedMediaKind;
  originalName: string;
  totalBytes: number;
  totalChunks: number;
  compress: boolean;
}): PrepareJobRecord {
  const jobId = createStagedToken();
  const ext = path.extname(params.originalName).toLowerCase() || ".mp4";
  const tempInputPath = path.join(getStagedDir(), `chunk-${jobId}${ext}`);
  const job: PrepareJobRecord = {
    jobId,
    tempInputPath,
    kind: params.kind,
    originalName: params.originalName,
    totalBytes: params.totalBytes,
    totalChunks: params.totalChunks,
    receivedChunks: new Set(),
    compress: params.compress,
    status: "uploading",
    createdAt: Date.now(),
  };
  jobStore.set(jobId, job);
  return job;
}

export function getPrepareJob(jobId: string): PrepareJobRecord | null {
  const job = jobStore.get(jobId);
  if (!job) return null;
  if (Date.now() - job.createdAt > STAGED_TTL_MS) {
    jobStore.delete(jobId);
    void fs.promises.unlink(job.tempInputPath).catch(() => {});
    return null;
  }
  return job;
}

export function deletePrepareJob(jobId: string): void {
  const job = jobStore.get(jobId);
  if (!job) return;
  job.cancelled = true;
  jobStore.delete(jobId);
  if (job.activeProc) {
    try {
      job.activeProc.kill("SIGKILL");
    } catch {
      // ignore if already exited
    }
    job.activeProc = undefined;
  }
  void fs.promises.unlink(job.tempInputPath).catch(() => {});
  if (job.compressedPath) {
    void fs.promises.unlink(job.compressedPath).catch(() => {});
  }
}

export async function purgeExpiredPrepareJobs(): Promise<void> {
  const cutoff = Date.now() - STAGED_TTL_MS;
  for (const [id, job] of jobStore.entries()) {
    if (job.createdAt < cutoff) {
      jobStore.delete(id);
      await fs.promises.unlink(job.tempInputPath).catch(() => {});
    }
  }
}
