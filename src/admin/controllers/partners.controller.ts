import { Request, Response } from "express";
import fs from "fs";
import path from "path";
import crypto from "crypto";
import { once } from "events";
import { parse } from "csv-parse/sync";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { uploadedFileUrl, deletePartnerFile } from "../../config/upload";
import { notifyPartner } from "../../shared/services/notification.service";
import { getWalletTotalsMap } from "../../shared/services/wallet.service";
import { uploadFromUrl, uploadVideoToStorage, deleteFromStorage, PartnerVideoFolder, toAbsoluteMediaUrl } from "../../common/utils/storage";
import { getUploadLimits } from "../../shared/services/uploadLimits.service";
import {
  compressVideoFullLength,
  createPrepareJob,
  createStagedToken,
  deletePrepareJob,
  getPrepareJob,
  getStagedMedia,
  getStagedDir,
  probeVideoMeta,
  purgeExpiredPrepareJobs,
  purgeExpiredStagedMedia,
  removeStagedMedia,
  saveStagedMedia,
  StagedMediaKind,
  stagedPublicSummary,
} from "../../common/utils/videoCompress";

type MulterFiles = { [field: string]: Express.Multer.File[] };

async function uploadToStreamAndCleanup(file: Express.Multer.File, folder: PartnerVideoFolder = "partnerPreviewClips"): Promise<string> {
  try {
    return await uploadVideoToStorage(file.path, file.filename, folder);
  } finally {
    await fs.promises.unlink(file.path).catch(() => {});
  }
}

function requireValidPartnerId(id: string): void {
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid partner id");
}

async function deleteStreamUrl(url?: string): Promise<void> {
  await deleteFromStorage(url).catch(() => {});
}

export async function listPendingPartners(_req: Request, res: Response) {
  const partners = await Partner.find({ verificationStatus: "in_review" }).sort({ createdAt: 1 });
  res.json({ partners });
}

export async function listPartners(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const { search, verificationStatus, isOnline, isReal, videoFilter } = req.query as Record<string, string | undefined>;

  const filter: Record<string, unknown> = {};
  if (search) {
    const regex = new RegExp(search, "i");
    filter.$or = [{ name: regex }, { phone: regex }, { email: regex }, { partnerCode: regex }];
  }
  if (verificationStatus) filter.verificationStatus = verificationStatus;
  if (isOnline === "true") filter.isOnline = true;
  else if (isOnline === "false") filter.isOnline = false;
  if (isReal === "true") filter.isReal = true;
  else if (isReal === "false") filter.isReal = false;

  if (videoFilter === "0") {
    filter.$and = [...((filter.$and as unknown[]) ?? []), { $or: [{ videos: { $exists: false } }, { videos: { $size: 0 } }] }];
  } else if (videoFilter === "1") {
    filter.videos = { $size: 1 };
  } else if (videoFilter === "2") {
    filter.videos = { $size: 2 };
  } else if (videoFilter === "3plus") {
    filter.$and = [...((filter.$and as unknown[]) ?? []), { "videos.2": { $exists: true } }];
  } else if (videoFilter === "no_preview") {
    filter.$and = [...((filter.$and as unknown[]) ?? []), { $or: [{ previewUrl: { $exists: false } }, { previewUrl: null }, { previewUrl: "" }] }];
  } else if (videoFilter === "no_reels") {
    filter.$and = [...((filter.$and as unknown[]) ?? []), { $or: [{ reels: { $exists: false } }, { reels: { $size: 0 } }] }];
  }

  const [partners, total] = await Promise.all([
    Partner.find(filter)
      .sort({ createdAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
    Partner.countDocuments(filter),
  ]);

  const walletMap = await getWalletTotalsMap(partners.map((p) => String(p._id)));

  res.json({
    page,
    limit,
    total,
    partners: partners.map((p) => ({
      ...p.toObject(),
      wallet: walletMap.get(String(p._id)) ?? { availablePaise: 0, pendingPaise: 0, earnedTodayPaise: 0 },
    })),
  });
}

export async function getPartner(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid partner id");

  const partner = await Partner.findById(id);
  if (!partner) throw new HttpError(404, "Partner not found");

  res.json({ partner });
}

export async function getPartnerVideos(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const partner = await Partner.findById(id).select("previewUrl videos reels");
  if (!partner) throw new HttpError(404, "Partner not found");

  res.json({ previewUrl: partner.previewUrl ?? null, videos: partner.videos ?? [], reels: partner.reels ?? [] });
}

export async function createPartner(req: Request, res: Response) {
  const { name, phone, email, age, languages, bio } = req.body as {
    name?: string;
    phone?: string;
    email?: string;
    age?: string | number;
    languages?: string[];
    bio?: string;
  };
  if (!name) throw new HttpError(400, "name is required");

  const avatarFile = (req.files as MulterFiles | undefined)?.avatar?.[0];
  const avatarUrl = avatarFile ? await uploadedFileUrl(avatarFile) : undefined;

  let partner;
  try {
    partner = await Partner.create({
      name,
      phone,
      email: email ? email.toLowerCase() : undefined,
      age: age !== undefined ? Number(age) : undefined,
      languages,
      bio,
      avatarUrl,
      verificationStatus: "in_review",
    });
  } catch (err) {
    if ((err as { code?: number }).code === 11000) {
      throw new HttpError(409, "Phone or email already in use");
    }
    throw err;
  }

  res.status(201).json({ partner });
}

// Multi-value CSV cells (languages, videos, reels) are pipe-separated since commas are the column delimiter.
const CSV_LIST_SEPARATOR = "|";

function splitCsvList(value?: string): string[] | undefined {
  if (!value) return undefined;
  const items = value
    .split(CSV_LIST_SEPARATOR)
    .map((v) => v.trim())
    .filter(Boolean);
  return items.length ? items : undefined;
}

export async function bulkImportPartners(req: Request, res: Response) {
  const file = req.file;
  if (!file) throw new HttpError(400, "file is required");

  let rows: Record<string, string>[];
  try {
    rows = parse(file.buffer, {
      columns: (header: string[]) => header.map((h) => h.trim().toLowerCase()),
      skip_empty_lines: true,
      trim: true,
      // A row with fewer cells than the header (common when a sheet is edited by hand) must not reject the whole file.
      relax_column_count: true,
    });
  } catch (err) {
    throw new HttpError(400, `Invalid CSV: ${(err as Error).message}`);
  }

  const rawCompress = (req.body as { compress?: string | boolean } | undefined)?.compress;
  const shouldCompress = rawCompress !== false && rawCompress !== "false" && rawCompress !== "0";
  const videoSuffix = shouldCompress ? "-hq2" : "";

  const created: { row: number; id: string; name: string }[] = [];
  const warnings: { row: number; id: string; name: string; missing: string[] }[] = [];
  const errors: { row: number; error: string }[] = [];

  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const rowNumber = i + 2; // account for the header row and 1-based line numbers

    const name = row.name?.trim();
    if (!name) {
      errors.push({ row: rowNumber, error: "name is required" });
      continue;
    }

    try {
      // Unique per row so re-importing the same CSV, or two rows pointing at the same source url, don't collide in storage.
      const uid = `${Date.now()}-${rowNumber}-${Math.round(Math.random() * 1e9)}`;

      const avatarSourceUrl = row.avatarurl?.trim() || row.imageurl?.trim();
      const selfieSourceUrl = row.selfieurl?.trim();
      const previewSourceUrl = row.previewurl?.trim();
      const videoSourceUrls = splitCsvList(row.videos);
      const reelSourceUrls = splitCsvList(row.reels);

      // Optimize images in parallel, then compress/upload videos sequentially to keep server RAM & CPU safe on Render/DO.
      const [avatarUrl, selfieImageUrl] = await Promise.all([
        avatarSourceUrl
          ? uploadFromUrl(avatarSourceUrl, `partners/csv-${uid}-avatar`, { optimizeImage: shouldCompress })
          : undefined,
        selfieSourceUrl
          ? uploadFromUrl(selfieSourceUrl, `partners/csv-${uid}-selfie`, { optimizeImage: shouldCompress })
          : undefined,
      ]);

      const previewUrl = previewSourceUrl
        ? await uploadFromUrl(previewSourceUrl, `partnerPreviewClips/csv-${uid}-preview${videoSuffix}.mp4`, {
            compressVideo: shouldCompress,
          })
        : undefined;

      let videos: string[] | undefined;
      if (videoSourceUrls) {
        videos = [];
        for (let vi = 0; vi < videoSourceUrls.length; vi++) {
          videos.push(
            await uploadFromUrl(videoSourceUrls[vi], `partnerPreviewClips/csv-${uid}-video-${vi}${videoSuffix}.mp4`, {
              compressVideo: shouldCompress,
            })
          );
        }
      }

      let reels: string[] | undefined;
      if (reelSourceUrls) {
        reels = [];
        for (let ri = 0; ri < reelSourceUrls.length; ri++) {
          reels.push(
            await uploadFromUrl(reelSourceUrls[ri], `partnerReels/csv-${uid}-reel-${ri}${videoSuffix}.mp4`, {
              compressVideo: shouldCompress,
            })
          );
        }
      }

      const ageRaw = row.age?.trim();
      const parsedAge = ageRaw ? Number(ageRaw) : undefined;
      const languages = splitCsvList(row.languages);

      const partner = await Partner.create({
        name,
        phone: row.phone?.trim() || undefined,
        email: row.email?.trim() ? row.email.trim().toLowerCase() : undefined,
        age: parsedAge !== undefined && Number.isFinite(parsedAge) ? parsedAge : undefined,
        languages,
        bio: row.bio?.trim() || undefined,
        avatarUrl,
        selfieImageUrl,
        previewUrl,
        videos,
        reels,
        isReal: false,
        isOnline: true,
        isSelfRegistered: false,
        // Never auto-approve CSV imports: keep them hidden until Admin reviews missing items and approves.
        verificationStatus: "in_review",
      });

      const missing: string[] = [];
      if (parsedAge === undefined || !Number.isFinite(parsedAge) || parsedAge < 18) missing.push("age (18+)");
      if (!languages?.length) missing.push("languages");
      if (!avatarUrl) missing.push("profile photo");
      if (!previewUrl) missing.push("preview video");
      missing.push("gallery image (min 1)");
      if (!videos?.length) missing.push("profile video (min 1)");
      if (missing.length > 0) {
        warnings.push({ row: rowNumber, id: String(partner._id), name: partner.name, missing });
      }

      created.push({ row: rowNumber, id: String(partner._id), name: partner.name });
    } catch (err) {
      const message = (err as { code?: number }).code === 11000 ? "Phone or email already in use" : (err as Error).message;
      errors.push({ row: rowNumber, error: message });
    }
  }

  res.status(201).json({ created: created.length, failed: errors.length, partners: created, warnings, errors });
}

export async function addPartnerAsset(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const file = req.file;
  if (!file) throw new HttpError(400, "asset file is required");

  const partner = await Partner.findById(id).select("assets");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(404, "Partner not found");
  }

  if ((partner.assets?.length ?? 0) >= 5) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(400, "Already has 5 gallery images");
  }

  partner.assets = [...(partner.assets ?? []), await uploadedFileUrl(file)];
  await partner.save();

  res.status(201).json({ partner });
}

export async function addPartnerPreviewVideo(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const file = req.file;
  if (!file) throw new HttpError(400, "previewVideo file is required");

  const partner = await Partner.findById(id).select("previewUrl");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(404, "Partner not found");
  }

  const previewUrl = await uploadToStreamAndCleanup(file);
  const oldPreviewUrl = partner.previewUrl;

  partner.previewUrl = previewUrl;
  await partner.save();

  await deleteFromStorage(oldPreviewUrl).catch(() => {});

  res.status(201).json({ partner });
}

export async function addPartnerVideo(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const file = req.file;
  if (!file) throw new HttpError(400, "video file is required");

  const partner = await Partner.findById(id).select("videos");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(404, "Partner not found");
  }

  const videoUrl = await uploadToStreamAndCleanup(file);
  const position = (req.body as { position?: string } | undefined)?.position;
  const existing = partner.videos ?? [];
  partner.videos = position === "first" ? [videoUrl, ...existing] : [...existing, videoUrl];
  await partner.save();

  res.status(201).json({ partner });
}

export async function reorderPartnerVideos(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const { videos: nextVideos } = req.body as { videos?: unknown };
  if (!Array.isArray(nextVideos) || !nextVideos.every((item) => typeof item === "string")) {
    throw new HttpError(400, "videos must be an array of video URLs");
  }

  const partner = await Partner.findById(id).select("videos");
  if (!partner) throw new HttpError(404, "Partner not found");

  const current = partner.videos ?? [];
  if (nextVideos.length !== current.length) {
    throw new HttpError(400, "videos must contain the exact same items as the partner's current list");
  }
  const currentSorted = [...current].sort();
  const nextSorted = [...nextVideos].sort();
  const sameSet = currentSorted.every((url, idx) => url === nextSorted[idx]);
  if (!sameSet) {
    throw new HttpError(400, "videos must contain the exact same items as the partner's current list");
  }

  partner.videos = nextVideos;
  await partner.save();

  res.json({ partner });
}

const VALID_STAGED_KINDS = new Set<StagedMediaKind>(["video", "preview", "reel"]);

export async function prepareStagedMedia(req: Request, res: Response) {
  await purgeExpiredStagedMedia();
  const file = req.file;
  if (!file) throw new HttpError(400, "file is required");

  const rawKind = String((req.body as { kind?: string } | undefined)?.kind ?? "video");
  if (!VALID_STAGED_KINDS.has(rawKind as StagedMediaKind)) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(400, "kind must be 'video', 'preview', or 'reel'");
  }
  const kind = rawKind as StagedMediaKind;
  const shouldCompress = String((req.body as { compress?: string } | undefined)?.compress ?? "true") !== "false";

  const summary = await processFileIntoStaged({
    inputPath: file.path,
    originalName: file.originalname,
    kind,
    shouldCompress,
    mimeType: file.mimetype || "video/mp4",
  });
  res.status(201).json({ staged: summary });
}

async function processFileIntoStaged(params: {
  inputPath: string;
  originalName: string;
  kind: StagedMediaKind;
  shouldCompress: boolean;
  mimeType: string;
  onProgress?: (pct: number) => void;
  onSpawn?: (proc: import("child_process").ChildProcess) => void;
  onCompressedPath?: (compressedPath: string) => void;
  isCancelled?: () => boolean;
}) {
  const { inputPath, originalName, kind, shouldCompress, onProgress, onSpawn, onCompressedPath, isCancelled } = params;
  const origStat = await fs.promises.stat(inputPath);
  const originalBytes = origStat.size;
  const token = createStagedToken();
  const compressedPath = path.join(getStagedDir(), `staged-${token}.mp4`);
  onCompressedPath?.(compressedPath);

  let finalPath = inputPath;
  let finalBytes = originalBytes;
  let wasCompressed = false;
  let mimeType = params.mimeType || "video/mp4";

  try {
    if (shouldCompress) {
      const inputMeta = await probeVideoMeta(inputPath);
      if (isCancelled?.()) {
        await fs.promises.unlink(inputPath).catch(() => {});
        await fs.promises.unlink(compressedPath).catch(() => {});
        throw new Error("Cancelled");
      }
      await compressVideoFullLength(inputPath, compressedPath, {
        durationSeconds: inputMeta.durationSeconds,
        onProgress,
        onSpawn,
      });
      if (isCancelled?.()) {
        await fs.promises.unlink(inputPath).catch(() => {});
        await fs.promises.unlink(compressedPath).catch(() => {});
        throw new Error("Cancelled");
      }
      const compStat = await fs.promises.stat(compressedPath);
      if (compStat.size > 0 && compStat.size < originalBytes) {
        finalPath = compressedPath;
        finalBytes = compStat.size;
        wasCompressed = true;
        mimeType = "video/mp4";
        await fs.promises.unlink(inputPath).catch(() => {});
      } else {
        await fs.promises.unlink(compressedPath).catch(() => {});
      }
    }

    const meta = await probeVideoMeta(finalPath);
    const savedPercent =
      originalBytes > 0 ? Math.max(0, Math.round(((originalBytes - finalBytes) / originalBytes) * 1000) / 10) : 0;
    const isPortrait = meta.width && meta.height ? meta.height >= meta.width : null;

    const limits = await getUploadLimits();
    const maxMb =
      kind === "preview"
        ? limits.previewVideoMaxMb
        : kind === "reel"
          ? limits.reelMaxMb
          : limits.profileVideoMaxMb;
    const exceedsLimit = finalBytes > maxMb * 1024 * 1024;

    const record = {
      token,
      filePath: finalPath,
      kind,
      originalName,
      originalBytes,
      finalBytes,
      savedPercent,
      wasCompressed,
      durationSeconds: meta.durationSeconds,
      width: meta.width,
      height: meta.height,
      isPortrait,
      createdAt: Date.now(),
      mimeType,
    };
    if (isCancelled?.()) {
      await fs.promises.unlink(finalPath).catch(() => {});
      throw new Error("Cancelled");
    }
    saveStagedMedia(record);
    return { ...stagedPublicSummary(record), maxMb, exceedsLimit };
  } catch (err) {
    await fs.promises.unlink(inputPath).catch(() => {});
    await fs.promises.unlink(compressedPath).catch(() => {});
    throw err;
  }
}

export async function initChunkedPrepare(req: Request, res: Response) {
  await purgeExpiredStagedMedia();
  await purgeExpiredPrepareJobs();

  const { originalName, totalBytes, totalChunks, kind: rawKind, compress } = req.body as {
    originalName?: string;
    totalBytes?: number;
    totalChunks?: number;
    kind?: string;
    compress?: boolean;
  };
  if (!originalName || typeof originalName !== "string") throw new HttpError(400, "originalName is required");
  const bytes = Number(totalBytes);
  const chunks = Number(totalChunks);
  if (!Number.isFinite(bytes) || bytes <= 0 || bytes > 500 * 1024 * 1024) {
    throw new HttpError(400, "totalBytes must be between 1 and 500 MB");
  }
  if (!Number.isInteger(chunks) || chunks <= 0 || chunks > 500) {
    throw new HttpError(400, "Invalid totalChunks");
  }
  const kind = (rawKind ?? "video") as StagedMediaKind;
  if (!VALID_STAGED_KINDS.has(kind)) throw new HttpError(400, "kind must be 'video', 'preview', or 'reel'");

  const job = createPrepareJob({
    kind,
    originalName,
    totalBytes: bytes,
    totalChunks: chunks,
    compress: compress !== false,
  });
  await fs.promises.writeFile(job.tempInputPath, Buffer.alloc(0));
  res.status(201).json({ jobId: job.jobId });
}

export async function appendPrepareChunk(req: Request, res: Response) {
  const isRaw = Buffer.isBuffer(req.body);
  const jobId = String((isRaw ? req.query.jobId : (req.body as { jobId?: string })?.jobId) ?? "").trim();
  const rawIndex = isRaw ? req.query.index : (req.body as { index?: string })?.index;
  if (!jobId) throw new HttpError(400, "jobId is required");
  const chunkIndex = Number(rawIndex);
  const chunkBuf: Buffer | undefined = isRaw ? (req.body as Buffer) : req.file?.buffer;
  if (!chunkBuf || chunkBuf.length === 0) throw new HttpError(400, "chunk is required");

  const job = getPrepareJob(jobId);
  if (!job) throw new HttpError(404, "Upload job not found or expired");
  if (job.status !== "uploading") throw new HttpError(409, "Upload job is already processing");
  if (!Number.isInteger(chunkIndex) || chunkIndex < 0 || chunkIndex >= job.totalChunks) {
    throw new HttpError(400, "Invalid chunk index");
  }
  // Allow idempotent retry of the exact last chunk if a proxy/tunnel dropped the response after writing.
  if (job.receivedChunks.has(chunkIndex)) {
    res.json({ ok: true, received: job.receivedChunks.size, totalChunks: job.totalChunks, duplicate: true });
    return;
  }
  if (chunkIndex !== job.receivedChunks.size) {
    throw new HttpError(409, `Expected chunk ${job.receivedChunks.size}, received ${chunkIndex}`);
  }

  await fs.promises.appendFile(job.tempInputPath, chunkBuf);
  job.receivedChunks.add(chunkIndex);
  res.json({ ok: true, received: job.receivedChunks.size, totalChunks: job.totalChunks });
}

export async function finishChunkedPrepare(req: Request, res: Response) {
  const { jobId } = req.body as { jobId?: string };
  if (!jobId) throw new HttpError(400, "jobId is required");

  const job = getPrepareJob(jobId);
  if (!job) throw new HttpError(404, "Upload job not found or expired");
  if (job.receivedChunks.size < job.totalChunks) {
    throw new HttpError(400, `Upload incomplete (${job.receivedChunks.size}/${job.totalChunks} chunks)`);
  }
  if (job.status === "processing") {
    res.status(202).json({ jobId: job.jobId, status: job.status });
    return;
  }
  if (job.status === "ready" && job.stagedSummary) {
    res.json({ jobId: job.jobId, status: job.status, staged: job.stagedSummary });
    return;
  }

  job.status = "processing";
  job.progressPct = 0;
  res.status(202).json({ jobId: job.jobId, status: "processing", progressPct: 0 });

  // Run compression asynchronously so tunnels / reverse proxies never hit HTTP 504 timeouts on 4K videos.
  void processFileIntoStaged({
    inputPath: job.tempInputPath,
    originalName: job.originalName,
    kind: job.kind,
    shouldCompress: job.compress,
    mimeType: "video/mp4",
    onProgress: (pct) => {
      if (!job.cancelled) job.progressPct = pct;
    },
    onSpawn: (proc) => {
      job.activeProc = proc;
      if (job.cancelled) {
        try {
          proc.kill("SIGKILL");
        } catch {
          // ignore
        }
      }
    },
    onCompressedPath: (p) => {
      job.compressedPath = p;
    },
    isCancelled: () => Boolean(job.cancelled),
  })
    .then((summary) => {
      job.activeProc = undefined;
      if (job.cancelled) {
        void removeStagedMedia(summary.token).catch(() => {});
        return;
      }
      job.status = "ready";
      job.progressPct = 100;
      job.stagedSummary = summary;
    })
    .catch((err) => {
      job.activeProc = undefined;
      if (job.cancelled) return;
      job.status = "error";
      job.error = err instanceof Error ? err.message : "Compression failed";
      void fs.promises.unlink(job.tempInputPath).catch(() => {});
    });
}

export async function getPrepareJobStatus(req: Request, res: Response) {
  const jobId = String(req.params.jobId);
  const job = getPrepareJob(jobId);
  if (!job) throw new HttpError(404, "Prepare job not found or expired");
  res.json({
    jobId: job.jobId,
    status: job.status,
    progressPct: job.progressPct ?? 0,
    ...(job.stagedSummary && { staged: job.stagedSummary }),
    ...(job.error && { error: job.error }),
  });
}

export async function cancelPrepareJob(req: Request, res: Response) {
  const jobId = String(req.params.jobId);
  deletePrepareJob(jobId);
  res.json({ ok: true });
}

export async function streamStagedMedia(req: Request, res: Response) {
  const token = String(req.params.token);
  const record = getStagedMedia(token);
  if (!record || !fs.existsSync(record.filePath)) {
    throw new HttpError(404, "Prepared video not found or expired");
  }

  const stat = await fs.promises.stat(record.filePath);
  const fileSize = stat.size;
  const range = req.headers.range;

  res.setHeader("Content-Type", record.mimeType);
  res.setHeader("Accept-Ranges", "bytes");
  res.setHeader("Cache-Control", "no-store");

  if (range) {
    const match = range.match(/bytes=(\d+)-(\d*)/);
    if (!match) {
      res.status(416).end();
      return;
    }
    const start = Number(match[1]);
    const end = match[2] ? Math.min(Number(match[2]), fileSize - 1) : fileSize - 1;
    if (start >= fileSize || start > end) {
      res.status(416).setHeader("Content-Range", `bytes */${fileSize}`).end();
      return;
    }
    res.status(206);
    res.setHeader("Content-Range", `bytes ${start}-${end}/${fileSize}`);
    res.setHeader("Content-Length", String(end - start + 1));
    fs.createReadStream(record.filePath, { start, end }).pipe(res);
    return;
  }

  res.setHeader("Content-Length", String(fileSize));
  fs.createReadStream(record.filePath).pipe(res);
}

export async function cancelStagedMedia(req: Request, res: Response) {
  const token = String(req.params.token);
  await removeStagedMedia(token);
  res.json({ ok: true });
}

export async function commitStagedMedia(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const { token, kind: requestedKind, position } = req.body as {
    token?: string;
    kind?: string;
    position?: string;
  };
  if (!token || typeof token !== "string") throw new HttpError(400, "token is required");

  const record = getStagedMedia(token);
  if (!record || !fs.existsSync(record.filePath)) {
    throw new HttpError(404, "Prepared video not found or expired. Please prepare it again.");
  }

  const kind: StagedMediaKind =
    requestedKind && VALID_STAGED_KINDS.has(requestedKind as StagedMediaKind)
      ? (requestedKind as StagedMediaKind)
      : record.kind;

  // Enforce the admin-configured Upload Limits (Settings page) on the final file going to R2.
  const limits = await getUploadLimits();
  const maxMb =
    kind === "preview"
      ? limits.previewVideoMaxMb
      : kind === "reel"
        ? limits.reelMaxMb
        : limits.profileVideoMaxMb;
  const label = kind === "preview" ? "Preview video" : kind === "reel" ? "Reel" : "Profile video";
  if (record.finalBytes > maxMb * 1024 * 1024) {
    throw new HttpError(
      400,
      `${label} final size (${(record.finalBytes / (1024 * 1024)).toFixed(2)} MB) exceeds the configured limit of ${maxMb} MB. Compress it or raise the limit in Settings.`
    );
  }

  const partner = await Partner.findById(id).select("partnerCode previewUrl videos reels");
  if (!partner) throw new HttpError(404, "Partner not found");

  const folder: PartnerVideoFolder = kind === "reel" ? "partnerReels" : "partnerPreviewClips";
  const slug = path
    .parse(record.originalName)
    .name.toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 40) || "video";
  const ext = record.wasCompressed ? ".mp4" : path.extname(record.filePath).toLowerCase() || ".mp4";
  const suffix = record.wasCompressed ? "-hq2" : "";
  const filename = `${partner.partnerCode ?? String(partner._id)}-${slug}-${Date.now()}${suffix}${ext}`;

  let uploadedUrl: string;
  try {
    uploadedUrl = await uploadVideoToStorage(record.filePath, filename, folder);
  } finally {
    await removeStagedMedia(token);
  }

  let oldPreviewUrl: string | undefined;
  if (kind === "preview") {
    oldPreviewUrl = partner.previewUrl;
    partner.previewUrl = uploadedUrl;
  } else if (kind === "reel") {
    partner.reels = [...(partner.reels ?? []), uploadedUrl];
  } else {
    const existing = partner.videos ?? [];
    partner.videos = position === "first" ? [uploadedUrl, ...existing] : [...existing, uploadedUrl];
  }
  await partner.save();

  if (oldPreviewUrl) await deleteFromStorage(oldPreviewUrl).catch(() => {});

  res.status(201).json({ partner, uploadedUrl });
}

// Standard IEEE 802.3 CRC32 lookup table so STORE-mode ZIP generation needs zero external packages on any Node version.
const CRC32_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let j = 0; j < 8; j++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[i] = c >>> 0;
  }
  return table;
})();

function crc32(buf: Buffer): number {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC32_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function dosDateTime(date: Date): { time: number; dosDate: number } {
  const year = Math.max(1980, date.getFullYear());
  const time = ((date.getHours() & 0x1f) << 11) | ((date.getMinutes() & 0x3f) << 5) | ((date.getSeconds() >> 1) & 0x1f);
  const dosDate = (((year - 1980) & 0x7f) << 9) | (((date.getMonth() + 1) & 0x0f) << 5) | (date.getDate() & 0x1f);
  return { time, dosDate };
}

function sanitizePathPart(value: string, maxLen = 40): string {
  return (
    value
      .trim()
      .replace(/[<>:"/\\|?*\x00-\x1f]/g, "")
      .replace(/\s+/g, "-")
      .replace(/-+/g, "-")
      .slice(0, maxLen) || "unknown"
  );
}

function urlBasenameSafe(url: string, fallback: string): string {
  try {
    const pathname = new URL(url).pathname;
    const raw = decodeURIComponent(path.basename(pathname));
    return raw.replace(/[<>:"/\\|?*\x00-\x1f]/g, "_").slice(0, 110) || fallback;
  } catch {
    return fallback;
  }
}

function uniqueZipBase(baseName: string, url: string, used: Set<string>): string {
  if (!used.has(baseName.toLowerCase())) {
    used.add(baseName.toLowerCase());
    return baseName;
  }
  const parsed = path.parse(baseName);
  const hash = crypto.createHash("sha1").update(url).digest("hex").slice(0, 8);
  const candidate = `${parsed.name}-${hash}${parsed.ext || ".mp4"}`;
  used.add(candidate.toLowerCase());
  return candidate;
}

function csvCell(value: string): string {
  return `"${value.replace(/"/g, '""')}"`;
}

export async function exportAllMediaZip(req: Request, res: Response) {
  const mode = String(req.query.mode ?? "partner") === "category" ? "category" : "partner";
  const rootName = mode === "category" ? "mitra-all-media-by-category" : "mitra-all-media";

  const partners = await Partner.find({})
    .select("name partnerCode videos previewUrl reels")
    .sort({ name: 1 })
    .lean();

  interface ExportEntry {
    zipPath: string;
    partnerFolder: string;
    partnerCode: string;
    partnerName: string;
    category: "profile-videos" | "preview-videos" | "reels";
    index: number;
    fileName: string;
    url: string;
  }

  const entries: ExportEntry[] = [];
  for (const p of partners) {
    const code = p.partnerCode ?? String(p._id);
    const partnerFolder = `${sanitizePathPart(code)}_${sanitizePathPart(p.name)}`;
    const usedProfile = new Set<string>();
    const usedPreview = new Set<string>();
    const usedReels = new Set<string>();

    const pushItem = (
      category: ExportEntry["category"],
      rawUrl: string,
      index: number,
      fallback: string,
      used: Set<string>
    ) => {
      const url = toAbsoluteMediaUrl(rawUrl) ?? rawUrl;
      if (!/^https?:\/\//i.test(url)) return;
      const base = uniqueZipBase(urlBasenameSafe(url, fallback), url, used);
      const fileName = mode === "category" ? `${partnerFolder}_${base}` : base;
      const zipPath =
        mode === "category"
          ? `${rootName}/${category}/${fileName}`
          : `${rootName}/${partnerFolder}/${category}/${fileName}`;
      entries.push({ zipPath, partnerFolder, partnerCode: code, partnerName: p.name, category, index, fileName, url });
    };

    (p.videos ?? []).forEach((u, idx) => pushItem("profile-videos", u, idx + 1, "video.mp4", usedProfile));
    if (p.previewUrl) pushItem("preview-videos", p.previewUrl, 1, "preview.mp4", usedPreview);
    (p.reels ?? []).forEach((u, idx) => pushItem("reels", u, idx + 1, "reel.mp4", usedReels));
  }

  res.setHeader("Content-Type", "application/zip");
  res.setHeader("Content-Disposition", `attachment; filename="${rootName}.zip"`);
  res.setHeader("Cache-Control", "no-store");

  const centralRecords: { nameBuf: Buffer; crc: number; size: number; offset: number; time: number; dosDate: number }[] = [];
  let offset = 0;
  const now = dosDateTime(new Date());

  const writeBuf = async (buf: Buffer) => {
    if (clientClosed || res.destroyed) return;
    if (!res.write(buf)) {
      await once(res, "drain").catch(() => {});
    }
  };

  const writeZipEntry = async (zipPath: string, data: Buffer) => {
    const nameBuf = Buffer.from(zipPath, "utf8");
    const checksum = crc32(data);
    const localHeader = Buffer.alloc(30);
    localHeader.writeUInt32LE(0x04034b50, 0);
    localHeader.writeUInt16LE(20, 4); // version needed
    localHeader.writeUInt16LE(0x0800, 6); // UTF-8 filename flag
    localHeader.writeUInt16LE(0, 8); // STORE (no deflate — MP4 already compressed)
    localHeader.writeUInt16LE(now.time, 10);
    localHeader.writeUInt16LE(now.dosDate, 12);
    localHeader.writeUInt32LE(checksum, 14);
    localHeader.writeUInt32LE(data.length, 18);
    localHeader.writeUInt32LE(data.length, 22);
    localHeader.writeUInt16LE(nameBuf.length, 26);
    localHeader.writeUInt16LE(0, 28);

    await writeBuf(localHeader);
    await writeBuf(nameBuf);
    await writeBuf(data);

    centralRecords.push({ nameBuf, crc: checksum, size: data.length, offset, time: now.time, dosDate: now.dosDate });
    offset += localHeader.length + nameBuf.length + data.length;
  };

  let clientClosed = false;
  res.on("close", () => {
    clientClosed = true;
  });

  const csvRows = ["partnerFolder,partnerCode,partnerName,category,index,fileName,sizeMB,status,url"];
  for (const entry of entries) {
    if (clientClosed) break;
    try {
      const response = await fetch(entry.url);
      if (!response.ok) {
        csvRows.push([
          csvCell(entry.partnerFolder),
          csvCell(entry.partnerCode),
          csvCell(entry.partnerName),
          entry.category,
          String(entry.index),
          csvCell(entry.fileName),
          "0.00",
          csvCell(`FAILED_HTTP_${response.status}`),
          csvCell(entry.url),
        ].join(","));
        continue;
      }
      const data = Buffer.from(await response.arrayBuffer());
      if (clientClosed) break;
      await writeZipEntry(entry.zipPath, data);
      csvRows.push([
        csvCell(entry.partnerFolder),
        csvCell(entry.partnerCode),
        csvCell(entry.partnerName),
        entry.category,
        String(entry.index),
        csvCell(entry.fileName),
        (data.length / (1024 * 1024)).toFixed(2),
        "OK",
        csvCell(entry.url),
      ].join(","));
    } catch (err) {
      csvRows.push([
        csvCell(entry.partnerFolder),
        csvCell(entry.partnerCode),
        csvCell(entry.partnerName),
        entry.category,
        String(entry.index),
        csvCell(entry.fileName),
        "0.00",
        csvCell(`FAILED_${err instanceof Error ? err.message : "error"}`),
        csvCell(entry.url),
      ].join(","));
    }
  }

  if (clientClosed) {
    res.end();
    return;
  }

  await writeZipEntry(`${rootName}/manifest.csv`, Buffer.from(csvRows.join("\n"), "utf8"));

  const centralStart = offset;
  let centralSize = 0;
  for (const rec of centralRecords) {
    const ch = Buffer.alloc(46);
    ch.writeUInt32LE(0x02014b50, 0);
    ch.writeUInt16LE(20, 4); // version made by
    ch.writeUInt16LE(20, 6); // version needed
    ch.writeUInt16LE(0x0800, 8); // UTF-8 flag
    ch.writeUInt16LE(0, 10); // STORE
    ch.writeUInt16LE(rec.time, 12);
    ch.writeUInt16LE(rec.dosDate, 14);
    ch.writeUInt32LE(rec.crc, 16);
    ch.writeUInt32LE(rec.size, 20);
    ch.writeUInt32LE(rec.size, 24);
    ch.writeUInt16LE(rec.nameBuf.length, 28);
    ch.writeUInt16LE(0, 30);
    ch.writeUInt16LE(0, 32);
    ch.writeUInt16LE(0, 34);
    ch.writeUInt16LE(0, 36);
    ch.writeUInt32LE(0, 38);
    ch.writeUInt32LE(rec.offset, 42);
    await writeBuf(ch);
    await writeBuf(rec.nameBuf);
    centralSize += ch.length + rec.nameBuf.length;
  }

  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(0, 4);
  eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(centralRecords.length, 8);
  eocd.writeUInt16LE(centralRecords.length, 10);
  eocd.writeUInt32LE(centralSize, 12);
  eocd.writeUInt32LE(centralStart, 16);
  eocd.writeUInt16LE(0, 20);
  await writeBuf(eocd);
  res.end();
}

export async function addPartnerReel(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const file = req.file;
  if (!file) throw new HttpError(400, "reel file is required");

  const partner = await Partner.findById(id).select("reels");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(404, "Partner not found");
  }

  const reelUrl = await uploadToStreamAndCleanup(file, "partnerReels");
  partner.reels = [...(partner.reels ?? []), reelUrl];
  await partner.save();

  res.status(201).json({ partner });
}

export async function deletePartnerAsset(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);
  const index = Number(req.params.index);

  const partner = await Partner.findById(id).select("assets");
  if (!partner) throw new HttpError(404, "Partner not found");

  const assets = partner.assets ?? [];
  if (!Number.isInteger(index) || index < 0 || index >= assets.length) {
    throw new HttpError(400, "Invalid asset index");
  }
  const [removedUrl] = assets.splice(index, 1);
  partner.assets = assets;
  await partner.save();

  await deletePartnerFile(removedUrl);

  res.json({ partner });
}

export async function deletePartnerAvatar(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const partner = await Partner.findById(id).select("avatarUrl");
  if (!partner) throw new HttpError(404, "Partner not found");

  const removedUrl = partner.avatarUrl;
  if (!removedUrl) throw new HttpError(404, "Partner has no profile photo");

  partner.avatarUrl = undefined;
  await partner.save();

  await deletePartnerFile(removedUrl);

  res.json({ partner });
}

export async function deletePartnerPreviewVideo(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);

  const partner = await Partner.findById(id).select("previewUrl");
  if (!partner) throw new HttpError(404, "Partner not found");

  const removedUrl = partner.previewUrl;
  if (!removedUrl) throw new HttpError(404, "Partner has no preview video");

  partner.previewUrl = undefined;
  await partner.save();

  await deleteStreamUrl(removedUrl);

  res.json({ partner });
}

export async function deletePartnerVideo(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);
  const index = Number(req.params.index);

  const partner = await Partner.findById(id).select("videos");
  if (!partner) throw new HttpError(404, "Partner not found");

  const videos = partner.videos ?? [];
  if (!Number.isInteger(index) || index < 0 || index >= videos.length) {
    throw new HttpError(400, "Invalid video index");
  }

  const [removedUrl] = videos.splice(index, 1);
  partner.videos = videos;
  await partner.save();

  await deleteStreamUrl(removedUrl);

  res.json({ partner });
}

export async function deletePartnerReel(req: Request, res: Response) {
  const id = String(req.params.id);
  requireValidPartnerId(id);
  const index = Number(req.params.index);

  const partner = await Partner.findById(id).select("reels");
  if (!partner) throw new HttpError(404, "Partner not found");

  const reels = partner.reels ?? [];
  if (!Number.isInteger(index) || index < 0 || index >= reels.length) {
    throw new HttpError(400, "Invalid reel index");
  }

  const [removedUrl] = reels.splice(index, 1);
  partner.reels = reels;
  await partner.save();

  await deleteStreamUrl(removedUrl);

  res.json({ partner });
}

export async function updatePartner(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid partner id");

  const existing = await Partner.findById(id).select("avatarUrl isReal");
  if (!existing) throw new HttpError(404, "Partner not found");

  const { name, phone, email, age, languages, bio, isOnline, isHidden } = req.body as {
    name?: string;
    phone?: string;
    email?: string;
    age?: string | number;
    languages?: string[];
    bio?: string;
    isOnline?: string | boolean;
    isHidden?: string | boolean;
  };

  const avatarFile = (req.files as MulterFiles | undefined)?.avatar?.[0];
  const avatarUrl = avatarFile ? await uploadedFileUrl(avatarFile) : undefined;
  const normalizedEmail = email ? email.toLowerCase() : undefined;
  // Non-real partners always stay isOnline=true, regardless of what's sent.
  const resolvedIsOnline =
    isOnline !== undefined ? (existing.isReal ? isOnline === true || isOnline === "true" : true) : undefined;
  const resolvedIsHidden = isHidden !== undefined ? isHidden === true || isHidden === "true" : undefined;

  let partner;
  try {
    partner = await Partner.findByIdAndUpdate(
      id,
      {
        $set: {
          ...(name !== undefined && { name }),
          ...(phone !== undefined && { phone }),
          ...(normalizedEmail !== undefined && { email: normalizedEmail }),
          ...(age !== undefined && { age: Number(age) }),
          ...(languages !== undefined && { languages }),
          ...(bio !== undefined && { bio }),
          ...(avatarUrl !== undefined && { avatarUrl }),
          ...(resolvedIsOnline !== undefined && { isOnline: resolvedIsOnline }),
          ...(resolvedIsHidden !== undefined && { isHidden: resolvedIsHidden }),
        },
      },
      { new: true }
    );
  } catch (err) {
    if ((err as { code?: number }).code === 11000) {
      throw new HttpError(409, "Phone or email already in use");
    }
    throw err;
  }
  if (!partner) throw new HttpError(404, "Partner not found");

  if (avatarFile && existing.avatarUrl) await deletePartnerFile(existing.avatarUrl);

  res.json({ partner });
}

// Shared with reports.controller.ts, which deletes the reported partner's account as a report-resolution action.
export async function deletePartnerAccount(id: string) {
  const partner = await Partner.findByIdAndDelete(id);
  if (!partner) throw new HttpError(404, "Partner not found");

  const imageUrls = [
    partner.avatarUrl,
    ...(partner.assets ?? []),
    partner.selfieImageUrl,
    partner.idDocument?.imageUrl,
  ].filter((url): url is string => Boolean(url));

  const videoUrls = [
    partner.previewUrl,
    ...(partner.videos ?? []),
    ...(partner.reels ?? []),
  ].filter((url): url is string => Boolean(url));

  await Promise.allSettled([
    ...imageUrls.map((url) => deletePartnerFile(url).catch(() => {})),
    ...videoUrls.map((url) => deleteStreamUrl(url)),
  ]);

  return partner;
}

export async function deletePartner(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid partner id");

  await deletePartnerAccount(id);

  res.json({ success: true });
}

export async function approvePartner(req: Request, res: Response) {
  const partner = await Partner.findById(req.params.id);
  if (!partner) throw new HttpError(404, "Partner not found");

  // Cloud (admin-created) partners rely on recorded profile videos for calls, so require at least 1 before approving.
  // Real self-registered partners take live Agora calls, so they are not blocked here.
  if (!partner.isSelfRegistered && (partner.videos?.length ?? 0) < 1) {
    throw new HttpError(400, "At least 1 profile video is required before approving this partner");
  }

  partner.verificationStatus = "approved";
  partner.rejectionReason = undefined;
  if (partner.isSelfRegistered) partner.isReal = true;
  await partner.save();
  await notifyPartner(
    String(partner._id),
    "verification_approved",
    "You're approved! 🎉",
    "You can now go online and start taking calls."
  );

  res.json({ partner });
}

export async function rejectPartner(req: Request, res: Response) {
  const { reason } = req.body as { reason?: string };
  const partner = await Partner.findById(req.params.id);
  if (!partner) throw new HttpError(404, "Partner not found");

  partner.verificationStatus = "rejected";
  partner.rejectionReason = reason || "Not specified";
  await partner.save();
  await notifyPartner(
    String(partner._id),
    "verification_rejected",
    "Verification not approved",
    partner.rejectionReason || "Please check your documents and submit again."
  );

  res.json({ partner });
}
