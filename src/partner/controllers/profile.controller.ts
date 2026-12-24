import { Request, Response } from "express";
import fs from "fs";
import { Partner, IPartner, IdDocumentType } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { uploadedFileUrl, deletePartnerFile, toAbsoluteMediaUrl } from "../../config/upload";
import { onlineSecondsToday } from "../../shared/services/presence.service";
import { uploadVideoToStorage, deleteFromStorage } from "../../common/utils/storage";
import { getTokenExpiry } from "../../common/utils/jwt";
import { blacklistToken } from "../../shared/services/tokenBlacklist.service";

function toClientPartner(partner: IPartner) {
  return {
    ...partner.toObject(),
    avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl),
    selfieImageUrl: toAbsoluteMediaUrl(partner.selfieImageUrl),
  };
}

export async function getMe(req: Request, res: Response) {
  const partner = await Partner.findById(req.actor!.id);
  if (!partner) throw new HttpError(404, "Partner not found");
  res.json({ partner: toClientPartner(partner), onlineSecondsToday: await onlineSecondsToday(String(partner._id)) });
}

export async function updateMe(req: Request, res: Response) {
  const existing = await Partner.findById(req.actor!.id).select("avatarUrl");
  if (!existing) throw new HttpError(404, "Partner not found");

  const { name, age, languages, bio, avatarUrl: avatarUrlField, phone, email } = req.body as {
    name?: string;
    age?: string | number;
    languages?: string[];
    bio?: string;
    avatarUrl?: string;
    phone?: string;
    email?: string;
  };

  if (age !== undefined) {
    const n = Number(age);
    if (!Number.isInteger(n) || n < 18) throw new HttpError(400, "Age must be a number, 18 or above");
  }

  const avatarFile = req.file;
  const avatarUrl = avatarFile ? await uploadedFileUrl(avatarFile) : avatarUrlField;

  const normalizedEmail = email ? email.toLowerCase() : undefined;

  let partner;
  try {
    partner = await Partner.findByIdAndUpdate(
      req.actor!.id,
      {
        $set: {
          ...(name && { name }),
          ...(age !== undefined && { age: Number(age) }),
          ...(languages && { languages }),
          ...(bio !== undefined && { bio }),
          ...(avatarUrl !== undefined && { avatarUrl }),
          ...(phone !== undefined && { phone }),
          ...(normalizedEmail !== undefined && { email: normalizedEmail }),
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

  if (avatarFile && existing.avatarUrl) {
    await deletePartnerFile(existing.avatarUrl);
  }

  res.json({ partner: toClientPartner(partner) });
}

export async function uploadPreviewVideo(req: Request, res: Response) {
  const file = req.file;
  if (!file) throw new HttpError(400, "previewVideo file is required");

  const partner = await Partner.findById(req.actor!.id).select("previewUrl");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => { });
    throw new HttpError(404, "Partner not found");
  }

  let previewUrl: string;
  try {
    previewUrl = await uploadVideoToStorage(file.path, file.filename, "partnerPreviewClips");
  } finally {
    await fs.promises.unlink(file.path).catch(() => { });
  }

  const oldPreviewUrl = partner.previewUrl;

  partner.previewUrl = previewUrl;
  await partner.save();

  await deleteFromStorage(oldPreviewUrl).catch(() => { });

  res.status(201).json({ partner });
}

export async function uploadVideo(req: Request, res: Response) {
  const file = req.file;
  if (!file) throw new HttpError(400, "video file is required");

  const partner = await Partner.findById(req.actor!.id).select("videos");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => { });
    throw new HttpError(404, "Partner not found");
  }

  let videoUrl: string;
  try {
    videoUrl = await uploadVideoToStorage(file.path, file.filename, "partnerPreviewClips");
  } finally {
    await fs.promises.unlink(file.path).catch(() => { });
  }

  partner.videos = [...(partner.videos ?? []), videoUrl];
  await partner.save();

  res.status(201).json({ partner });
}

export async function getVideos(req: Request, res: Response) {
  const partner = await Partner.findById(req.actor!.id).select("previewUrl videos reels");
  if (!partner) throw new HttpError(404, "Partner not found");

  res.json({ previewUrl: partner.previewUrl ?? null, videos: partner.videos ?? [], reels: partner.reels ?? [] });
}

export async function deletePreviewVideo(req: Request, res: Response) {
  const partner = await Partner.findById(req.actor!.id).select("previewUrl");
  if (!partner) throw new HttpError(404, "Partner not found");

  const removedUrl = partner.previewUrl;
  if (!removedUrl) throw new HttpError(404, "You have no preview video");

  partner.previewUrl = undefined;
  await partner.save();

  await deleteFromStorage(removedUrl).catch(() => {});

  res.json({ partner });
}

export async function deleteVideo(req: Request, res: Response) {
  const index = Number(req.params.index);

  const partner = await Partner.findById(req.actor!.id).select("videos");
  if (!partner) throw new HttpError(404, "Partner not found");

  const videos = partner.videos ?? [];
  if (!Number.isInteger(index) || index < 0 || index >= videos.length) {
    throw new HttpError(400, "Invalid video index");
  }

  const [removedUrl] = videos.splice(index, 1);
  partner.videos = videos;
  await partner.save();

  await deleteFromStorage(removedUrl).catch(() => {});

  res.json({ partner });
}

export async function uploadReel(req: Request, res: Response) {
  const file = req.file;
  if (!file) throw new HttpError(400, "reel file is required");

  const partner = await Partner.findById(req.actor!.id).select("reels");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => { });
    throw new HttpError(404, "Partner not found");
  }

  let reelUrl: string;
  try {
    reelUrl = await uploadVideoToStorage(file.path, file.filename, "partnerReels");
  } finally {
    await fs.promises.unlink(file.path).catch(() => { });
  }

  partner.reels = [...(partner.reels ?? []), reelUrl];
  await partner.save();

  res.status(201).json({ partner });
}

export async function deleteReel(req: Request, res: Response) {
  const index = Number(req.params.index);

  const partner = await Partner.findById(req.actor!.id).select("reels");
  if (!partner) throw new HttpError(404, "Partner not found");

  const reels = partner.reels ?? [];
  if (!Number.isInteger(index) || index < 0 || index >= reels.length) {
    throw new HttpError(400, "Invalid reel index");
  }

  const [removedUrl] = reels.splice(index, 1);
  partner.reels = reels;
  await partner.save();

  await deleteFromStorage(removedUrl).catch(() => {});

  res.json({ partner });
}

export async function uploadAsset(req: Request, res: Response) {
  const file = req.file;
  if (!file) throw new HttpError(400, "asset file is required");

  const partner = await Partner.findById(req.actor!.id).select("assets");
  if (!partner) {
    await fs.promises.unlink(file.path).catch(() => { });
    throw new HttpError(404, "Partner not found");
  }

  if ((partner.assets?.length ?? 0) >= 5) {
    await fs.promises.unlink(file.path).catch(() => { });
    throw new HttpError(400, "Already has 5 gallery images");
  }

  partner.assets = [...(partner.assets ?? []), await uploadedFileUrl(file)];
  await partner.save();

  res.status(201).json({ partner: toClientPartner(partner) });
}

export async function deleteAsset(req: Request, res: Response) {
  const index = Number(req.params.index);

  const partner = await Partner.findById(req.actor!.id).select("assets");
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

  res.json({ partner: toClientPartner(partner) });
}

export async function deleteMe(req: Request, res: Response) {
  const partner = await Partner.findByIdAndDelete(req.actor!.id);
  if (!partner) throw new HttpError(404, "Partner not found");

  const localFiles = [partner.avatarUrl, partner.selfieImageUrl, partner.idDocument?.imageUrl, ...(partner.assets ?? [])].filter(
    (url): url is string => !!url
  );
  await Promise.all(localFiles.map((url) => deletePartnerFile(url)));

  const streamVideos = [partner.previewUrl, ...(partner.videos ?? []), ...(partner.reels ?? [])].filter(
    (url): url is string => !!url
  );
  await Promise.all(streamVideos.map((url) => deleteFromStorage(url).catch(() => { })));

  await blacklistToken(req.token!, getTokenExpiry(req.token!));

  res.json({ success: true });
}

export async function submitVerification(req: Request, res: Response) {
  const { idType, age, name } = req.body as { idType?: IdDocumentType; age?: string | number; name?: string };
  const files = req.files as { [field: string]: Express.Multer.File[] } | undefined;
  const idImage = files?.idImage?.[0];
  const selfieImage = files?.selfieImage?.[0];

  if (!idType) throw new HttpError(400, "idType is required");
  if (!idImage || !selfieImage) throw new HttpError(400, "idImage and selfieImage files are required");

  const removeUploads = () =>
    Promise.all([idImage, selfieImage].map((f) => fs.promises.unlink(f.path).catch(() => { })));

  const partner = await Partner.findById(req.actor!.id);
  if (!partner) {
    await removeUploads();
    throw new HttpError(404, "Partner not found");
  }
  if (partner.verificationStatus === "approved") {
    await removeUploads();
    throw new HttpError(409, "Already verified");
  }

  partner.idDocument = { type: idType, imageUrl: await uploadedFileUrl(idImage) };
  partner.selfieImageUrl = await uploadedFileUrl(selfieImage);
  partner.verificationStatus = "in_review";
  partner.rejectionReason = undefined;
  if (age !== undefined) partner.age = Number(age);
  if (name) partner.name = name;
  await partner.save();

  res.status(201).json({ partner });
}
