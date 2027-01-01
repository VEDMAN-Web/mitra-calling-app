import { Request, Response } from "express";
import { User, IUser } from "../../models/User";
import { HttpError } from "../../common/utils/HttpError";
import { uploadedUserFileUrl, deleteUserImage, toAbsoluteMediaUrl } from "../../config/upload";
import { getTokenExpiry } from "../../common/utils/jwt";
import { blacklistToken } from "../../shared/services/tokenBlacklist.service";
import { getHiddenPartnerIds } from "./discover.controller";
import { blockedPartnerIdsOf } from "../../shared/services/block.service";
import { getEffectiveFreeCallAvailable } from "../../shared/services/deviceFreeTrial.service";

function toClientUser(user: IUser) {
  const imageUrl = toAbsoluteMediaUrl(user.imageUrl);
  const avatarUrl = toAbsoluteMediaUrl(user.avatarUrl) ?? imageUrl;
  return { ...user.toObject(), avatarUrl, imageUrl };
}

export async function getMe(req: Request, res: Response) {
  const user = await User.findById(req.userId);
  if (!user) throw new HttpError(404, "User not found");

  user.freeCallAvailable = await getEffectiveFreeCallAvailable(user);
  const excludedIds = new Set((await getHiddenPartnerIds()).map(String));
  const visibleFavorites = user.favorites.filter((id) => !excludedIds.has(String(id)));
  const clientUser = toClientUser(user);
  const blockedPartnerIds = await blockedPartnerIdsOf(String(user._id));

  res.json({
    user: { ...clientUser, favorites: visibleFavorites },
    totalFavorites: visibleFavorites.length,
    blockedPartnerIds,
  });
}

export async function updateMe(req: Request, res: Response) {
  const existing = await User.findById(req.userId).select("imageUrl");
  if (!existing) throw new HttpError(404, "User not found");

  const { name, age, bio, avatarUrl } = req.body as {
    name?: string;
    age?: number | string;
    bio?: string;
    avatarUrl?: string;
  };

  const parsedAge = age !== undefined ? Number(age) : undefined;
  if (parsedAge !== undefined && parsedAge < 18) {
    throw new HttpError(400, "age must be 18 or older");
  }

  const imageFile = req.file;
  const imageUrl = imageFile ? await uploadedUserFileUrl(imageFile) : undefined;

  const user = await User.findByIdAndUpdate(
    req.userId,
    {
      $set: {
        ...(name && { name }),
        ...(parsedAge !== undefined && { age: parsedAge }),
        ...(bio !== undefined && { bio }),
        ...(avatarUrl !== undefined && { avatarUrl }),
        ...(imageUrl !== undefined && { imageUrl }),
      },
    },
    { new: true }
  );
  if (!user) throw new HttpError(404, "User not found");

  if (imageUrl && existing.imageUrl) {
    await deleteUserImage(existing.imageUrl);
  }

  res.json({ user: toClientUser(user) });
}

export async function deleteMe(req: Request, res: Response) {
  const user = await User.findByIdAndDelete(req.userId);
  if (!user) throw new HttpError(404, "User not found");

  if (user.imageUrl) {
    await deleteUserImage(user.imageUrl);
  }

  await blacklistToken(req.token!, getTokenExpiry(req.token!));

  res.json({ success: true });
}

export async function getUserById(req: Request, res: Response) {
  const user = await User.findById(req.params.id).select("name age bio avatarUrl imageUrl createdAt");
  if (!user) throw new HttpError(404, "User not found");
  res.json({ user: toClientUser(user) });
}
