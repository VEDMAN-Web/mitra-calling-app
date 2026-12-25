import { Request, Response } from "express";
import fs from "fs";
import { parse } from "csv-parse/sync";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { uploadedFileUrl, deletePartnerFile } from "../../config/upload";
import { notifyPartner } from "../../shared/services/notification.service";
import { getWalletTotalsMap } from "../../shared/services/wallet.service";
import { uploadFromUrl, uploadVideoToStorage, deleteFromStorage, PartnerVideoFolder } from "../../common/utils/storage";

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
  const { search, verificationStatus, isOnline } = req.query as Record<string, string | undefined>;

  const filter: Record<string, unknown> = {};
  if (search) {
    const regex = new RegExp(search, "i");
    filter.$or = [{ name: regex }, { phone: regex }, { email: regex }];
  }
  if (verificationStatus) filter.verificationStatus = verificationStatus;
  if (isOnline === "true") filter.isOnline = true;
  else if (isOnline === "false") filter.isOnline = false;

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

  const created: { row: number; id: string; name: string }[] = [];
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

      const [avatarUrl, selfieImageUrl, previewUrl, videos, reels] = await Promise.all([
        avatarSourceUrl ? uploadFromUrl(avatarSourceUrl, `partners/csv-${uid}-avatar`) : undefined,
        selfieSourceUrl ? uploadFromUrl(selfieSourceUrl, `partners/csv-${uid}-selfie`) : undefined,
        previewSourceUrl ? uploadFromUrl(previewSourceUrl, `partnerPreviewClips/csv-${uid}-preview.mp4`) : undefined,
        videoSourceUrls
          ? Promise.all(
              videoSourceUrls.map((url, vi) => uploadFromUrl(url, `partnerPreviewClips/csv-${uid}-video-${vi}.mp4`))
            )
          : undefined,
        reelSourceUrls
          ? Promise.all(reelSourceUrls.map((url, ri) => uploadFromUrl(url, `partnerReels/csv-${uid}-reel-${ri}.mp4`)))
          : undefined,
      ]);

      const partner = await Partner.create({
        name,
        phone: row.phone?.trim() || undefined,
        email: row.email?.trim() ? row.email.trim().toLowerCase() : undefined,
        age: row.age?.trim() ? Number(row.age) : undefined,
        languages: splitCsvList(row.languages),
        bio: row.bio?.trim() || undefined,
        avatarUrl,
        selfieImageUrl,
        previewUrl,
        videos,
        reels,
        isReal: false,
        isOnline: true,
        isSelfRegistered: false,
        verificationStatus: "approved",
      });
      created.push({ row: rowNumber, id: String(partner._id), name: partner.name });
    } catch (err) {
      const message = (err as { code?: number }).code === 11000 ? "Phone or email already in use" : (err as Error).message;
      errors.push({ row: rowNumber, error: message });
    }
  }

  res.status(201).json({ created: created.length, failed: errors.length, partners: created, errors });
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
  partner.videos = [...(partner.videos ?? []), videoUrl];
  await partner.save();

  res.status(201).json({ partner });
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
  if (assets.length <= 3) {
    throw new HttpError(400, "At least 3 gallery images are required");
  }

  const [removedUrl] = assets.splice(index, 1);
  partner.assets = assets;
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

  const { name, phone, email, age, languages, bio, isOnline } = req.body as {
    name?: string;
    phone?: string;
    email?: string;
    age?: string | number;
    languages?: string[];
    bio?: string;
    isOnline?: string | boolean;
  };

  const avatarFile = (req.files as MulterFiles | undefined)?.avatar?.[0];
  const avatarUrl = avatarFile ? await uploadedFileUrl(avatarFile) : undefined;
  const normalizedEmail = email ? email.toLowerCase() : undefined;
  // Non-real partners always stay isOnline=true, regardless of what's sent.
  const resolvedIsOnline =
    isOnline !== undefined ? (existing.isReal ? isOnline === true || isOnline === "true" : true) : undefined;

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

  if (partner.avatarUrl) await deletePartnerFile(partner.avatarUrl);
  if (partner.assets?.length) await Promise.all(partner.assets.map((url) => deletePartnerFile(url)));
  if (partner.previewUrl) await deleteStreamUrl(partner.previewUrl);
  if (partner.videos?.length) await Promise.all(partner.videos.map((url) => deleteStreamUrl(url)));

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
