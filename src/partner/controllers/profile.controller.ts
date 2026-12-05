import { Request, Response } from "express";
import fs from "fs";
import { Partner, IPartner, IdDocumentType } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { uploadedFileUrl, deletePartnerFile } from "../../config/upload";
import { onlineSecondsToday } from "../../shared/services/presence.service";
import { uploadPreviewVideo as uploadPreviewVideoToDrive, deleteDriveFile, extractDriveFileId } from "../../common/utils/googleDrive";
import { getTokenExpiry } from "../../common/utils/jwt";
import { blacklistToken } from "../../shared/services/tokenBlacklist.service";

function toClientPartner(partner: IPartner) {
  const fileBaseUrl = process.env.FILE_BASE_URL || "";
  return {
    ...partner.toObject(),
    avatarUrl: partner.avatarUrl ? `${fileBaseUrl}${partner.avatarUrl}` : partner.avatarUrl,
    selfieImageUrl: partner.selfieImageUrl ? `${fileBaseUrl}${partner.selfieImageUrl}` : partner.selfieImageUrl,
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

  const { name, languages, bio, avatarUrl: avatarUrlField, phone, email } = req.body as {
    name?: string;
    languages?: string[];
    bio?: string;
    avatarUrl?: string;
    phone?: string;
    email?: string;
  };

  const avatarFile = req.file;
  const avatarUrl = avatarFile ? uploadedFileUrl(avatarFile.filename) : avatarUrlField;

  const normalizedEmail = email ? email.toLowerCase() : undefined;

  let partner;
  try {
    partner = await Partner.findByIdAndUpdate(
      req.actor!.id,
      {
        $set: {
          ...(name && { name }),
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
    await fs.promises.unlink(file.path).catch(() => {});
    throw new HttpError(404, "Partner not found");
  }

  let previewUrl: string;
  try {
    previewUrl = await uploadPreviewVideoToDrive(file.path, file.originalname, file.mimetype, String(partner._id));
  } finally {
    await fs.promises.unlink(file.path).catch(() => {});
  }

  const oldFileId = partner.previewUrl ? extractDriveFileId(partner.previewUrl) : null;

  partner.previewUrl = previewUrl;
  await partner.save();

  if (oldFileId) {
    await deleteDriveFile(oldFileId).catch(() => {});
  }

  res.status(201).json({ partner });
}

export async function uploadVideos(req: Request, res: Response) {
  const files = (req.files as Express.Multer.File[] | undefined) ?? [];
  const cleanup = () => Promise.all(files.map((f) => fs.promises.unlink(f.path).catch(() => {})));

  if (files.length !== 3) {
    await cleanup();
    throw new HttpError(400, "Exactly 3 videos are required");
  }

  const partner = await Partner.findById(req.actor!.id).select("videos");
  if (!partner) {
    await cleanup();
    throw new HttpError(404, "Partner not found");
  }

  const oldVideos = partner.videos;
  let videoUrls: string[];
  try {
    videoUrls = await Promise.all(
      files.map((f) => uploadPreviewVideoToDrive(f.path, f.originalname, f.mimetype, String(partner._id)))
    );
  } finally {
    await cleanup();
  }

  partner.videos = videoUrls;
  await partner.save();

  if (oldVideos?.length) {
    await Promise.all(
      oldVideos.map((url) => {
        const fileId = extractDriveFileId(url);
        return fileId ? deleteDriveFile(fileId).catch(() => {}) : Promise.resolve();
      })
    );
  }

  res.status(201).json({ partner });
}

export async function uploadAssets(req: Request, res: Response) {
  const files = (req.files as Express.Multer.File[] | undefined) ?? [];
  const cleanup = () => Promise.all(files.map((f) => fs.promises.unlink(f.path).catch(() => {})));

  if (files.length < 3) {
    await cleanup();
    throw new HttpError(400, "At least 3 asset images are required");
  }

  const partner = await Partner.findById(req.actor!.id).select("assets");
  if (!partner) {
    await cleanup();
    throw new HttpError(404, "Partner not found");
  }

  const oldAssets = partner.assets;
  partner.assets = files.map((f) => uploadedFileUrl(f.filename));
  await partner.save();

  if (oldAssets?.length) await Promise.all(oldAssets.map((url) => deletePartnerFile(url)));

  res.status(201).json({ partner: toClientPartner(partner) });
}

export async function deleteMe(req: Request, res: Response) {
  const partner = await Partner.findByIdAndDelete(req.actor!.id);
  if (!partner) throw new HttpError(404, "Partner not found");

  const localFiles = [partner.avatarUrl, partner.selfieImageUrl, partner.idDocument?.imageUrl, ...(partner.assets ?? [])].filter(
    (url): url is string => !!url
  );
  await Promise.all(localFiles.map((url) => deletePartnerFile(url)));

  const driveFiles = [partner.previewUrl, ...(partner.videos ?? [])].filter((url): url is string => !!url);
  await Promise.all(
    driveFiles.map((url) => {
      const fileId = extractDriveFileId(url);
      return fileId ? deleteDriveFile(fileId).catch(() => {}) : Promise.resolve();
    })
  );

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
    Promise.all([idImage, selfieImage].map((f) => fs.promises.unlink(f.path).catch(() => {})));

  const partner = await Partner.findById(req.actor!.id);
  if (!partner) {
    await removeUploads();
    throw new HttpError(404, "Partner not found");
  }
  if (partner.verificationStatus === "approved") {
    await removeUploads();
    throw new HttpError(409, "Already verified");
  }

  partner.idDocument = { type: idType, imageUrl: uploadedFileUrl(idImage.filename) };
  partner.selfieImageUrl = uploadedFileUrl(selfieImage.filename);
  partner.verificationStatus = "in_review";
  partner.rejectionReason = undefined;
  if (age !== undefined) partner.age = Number(age);
  if (name) partner.name = name;
  await partner.save();

  res.status(201).json({ partner });
}
