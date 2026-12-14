import { Request, Response } from "express";
import { Types } from "mongoose";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { PartnerVideoView } from "../../models/PartnerVideoView";
import { CallLog, CallStatus } from "../../models/CallLog";
import { getOrCreateConversation, postMessage } from "../../shared/services/chat.service";
import { broadcastNewMessage } from "../../sockets/chat.socket";
import { HttpError } from "../../common/utils/HttpError";
import { isBlocked, isBlockedByUser, blockedPartnerIdsOf } from "../../shared/services/block.service";
import { toAbsoluteMediaUrl } from "../../config/upload";

const DEFAULT_GREETING = "Hey! Nice to meet you 😊";
const ACTIVE_CALL_STATUSES: CallStatus[] = ["pending", "ongoing"];

function toAbsoluteUrls(paths?: string[]): string[] | undefined {
  return paths?.map((p) => toAbsoluteMediaUrl(p)!);
}

export async function listDiscoverFeed(req: Request, res: Response) {
  const limit = Math.min(50, Number(req.query.limit) || 10);

  const me = await User.findById(req.userId).select("favorites");
  const favorites = new Set((me?.favorites || []).map((id) => String(id)));

  const views = await PartnerVideoView.find({ userId: req.userId }).select("partnerId watchedUrls");
  const watchedCountByPartner = new Map(views.map((v) => [String(v.partnerId), v.watchedUrls.length]));
  const partnersWithVideos = await Partner.find({ _id: { $in: views.map((v) => v.partnerId) } }).select("videos isReal");
  // A non-real partner with no unwatched videos left has nothing to show, online or not; a real
  // partner is always directly callable regardless of her video reel, so she never gets excluded this way.
  const exhaustedPartnerIds = partnersWithVideos
    .filter((p) => !p.isReal && (p.videos?.length || 0) > 0 && (watchedCountByPartner.get(String(p._id)) || 0) >= p.videos!.length)
    .map((p) => p._id);

  const blockedPartnerIds = await blockedPartnerIdsOf(String(req.userId));
  const excludedPartnerIds = [...exhaustedPartnerIds, ...blockedPartnerIds];

  const filter: Record<string, unknown> = { verificationStatus: "approved", isSelfRegistered: true, isReal: true };
  if (excludedPartnerIds.length) filter._id = { $nin: excludedPartnerIds };

  const projection = {
    name: 1,
    age: 1,
    bio: 1,
    avatarUrl: 1,
    assets: 1,
    selfieImageUrl: 1,
    previewUrl: 1,
    languages: 1,
    isOnline: 1,
    isReal: 1,
  };

  // Online partners are shown first (shuffled among themselves), then offline ones fill the rest.
  const onlinePartners = await Partner.aggregate([
    { $match: { ...filter, isOnline: true } },
    { $sample: { size: limit } },
    { $project: projection },
  ]);

  const remaining = limit - onlinePartners.length;
  const offlinePartners = remaining > 0
    ? await Partner.aggregate([
      { $match: { ...filter, isOnline: false } },
      { $sample: { size: remaining } },
      { $project: projection },
    ])
    : [];

  const partners = [...onlinePartners, ...offlinePartners];

  const busyPartnerIds = new Set(
    (
      await CallLog.find({
        partnerId: { $in: partners.map((p) => p._id) },
        status: { $in: ACTIVE_CALL_STATUSES },
      }).select("partnerId")
    ).map((c) => String(c.partnerId))
  );

  res.json({
    limit,
    profiles: partners.map((p) => ({
      id: p._id,
      name: p.name,
      age: p.age,
      bio: p.bio,
      avatarUrl: toAbsoluteMediaUrl(p.avatarUrl),
      assets: toAbsoluteUrls(p.assets),
      selfieImageUrl: toAbsoluteMediaUrl(p.selfieImageUrl),
      previewUrl: p.previewUrl,
      languages: p.languages,
      isOnline: p.isOnline,
      isReal: p.isReal,
      isOnCall: busyPartnerIds.has(String(p._id)),
      isFavorited: favorites.has(String(p._id)),
    })),
  });
}

export async function getDiscoverProfile(req: Request, res: Response) {
  const partnerId = String(req.params.id);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const me = await User.findById(req.userId).select("favorites");
  const favorites = new Set((me?.favorites || []).map((id) => String(id)));

  const partner = await Partner.findOne({ _id: partnerId, verificationStatus: "approved" }).select(
    "name age bio avatarUrl assets selfieImageUrl previewUrl languages isOnline isReal createdAt"
  );
  if (!partner) throw new HttpError(404, "Partner not found");

  const isOnCall = !!(await CallLog.exists({ partnerId: partner._id, status: { $in: ACTIVE_CALL_STATUSES } }));

  res.json({
    profile: {
      id: partner._id,
      name: partner.name,
      age: partner.age,
      bio: partner.bio,
      avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl),
      assets: toAbsoluteUrls(partner.assets),
      selfieImageUrl: toAbsoluteMediaUrl(partner.selfieImageUrl),
      previewUrl: partner.previewUrl,
      languages: partner.languages,
      isOnline: partner.isOnline,
      isReal: partner.isReal,
      isOnCall,
      isFavorited: favorites.has(String(partner._id)),
      createdAt: partner.createdAt,
    },
  });
}

export async function listReelsFeed(req: Request, res: Response) {
  const limit = Math.min(50, Number(req.query.limit) || 10);

  const me = await User.findById(req.userId).select("favorites");
  const favorites = new Set((me?.favorites || []).map((id) => String(id)));

  const blockedPartnerIds = await blockedPartnerIdsOf(String(req.userId));

  const filter: Record<string, unknown> = {
    verificationStatus: "approved",
    reels: { $exists: true, $not: { $size: 0 } },
  };
  if (blockedPartnerIds.length) filter._id = { $nin: blockedPartnerIds };

  // Oversample since some sampled partners may have nothing left unwatched for this user.
  const candidates = await Partner.aggregate([
    { $match: filter },
    { $sample: { size: limit * 3 } },
    { $project: { name: 1, age: 1, avatarUrl: 1, reels: 1 } },
  ]);

  const views = await PartnerVideoView.find({
    userId: req.userId,
    partnerId: { $in: candidates.map((p) => p._id) },
  }).select("partnerId watchedUrls");
  const watchedByPartner = new Map(views.map((v) => [String(v.partnerId), new Set(v.watchedUrls)]));

  const reels: {
    partnerId: unknown;
    name: string;
    age?: number;
    avatarUrl?: string;
    reelUrl: string;
    reelIndex: number;
    isFavorited: boolean;
  }[] = [];

  for (const partner of candidates) {
    if (reels.length >= limit) break;
    const watched = watchedByPartner.get(String(partner._id));
    const partnerReels = partner.reels as string[];
    const reelIndex = partnerReels.findIndex((url) => !watched?.has(url));
    if (reelIndex === -1) continue;

    reels.push({
      partnerId: partner._id,
      name: partner.name,
      age: partner.age,
      avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl),
      reelUrl: partnerReels[reelIndex],
      reelIndex,
      isFavorited: favorites.has(String(partner._id)),
    });
  }

  res.json({ limit, reels });
}

async function nextUnwatchedVideo(userId: string, partnerId: string, videos?: string[]) {
  const view = await PartnerVideoView.findOne({ userId, partnerId }).select("watchedUrls");
  const watched = new Set(view?.watchedUrls || []);

  const index = (videos || []).findIndex((v) => !watched.has(v));
  const url = index === -1 ? undefined : videos![index];

  return url ? { url, index } : null;
}

export async function getPartnerVideos(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const partner = await Partner.findById(partnerId).select("videos isOnline isReal");
  if (!partner) throw new HttpError(404, "Partner not found");

  if (partner.isOnline && partner.isReal) {
    const isBusy = await CallLog.exists({ partnerId, status: { $in: ACTIVE_CALL_STATUSES } });
    if (!isBusy) {
      return res.json({ _id: partner._id, flag: "real", video: null });
    }
  }

  const video = await nextUnwatchedVideo(String(req.userId), partnerId, partner.videos);

  res.json({ _id: partner._id, flag: "video", video });
}

export async function getPartnerVideoFallback(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const partner = await Partner.findById(partnerId).select("videos");
  if (!partner) throw new HttpError(404, "Partner not found");

  const video = await nextUnwatchedVideo(String(req.userId), partnerId, partner.videos);

  res.json({ _id: partner._id, video });
}

export async function markPartnerVideoWatched(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  const url = String(req.body?.url || "").trim();
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");
  if (!url) throw new HttpError(400, "Video url is required");

  const partner = await Partner.findById(partnerId).select("videos reels");
  if (!partner) throw new HttpError(404, "Partner not found");
  if (!partner.videos?.includes(url) && !partner.reels?.includes(url)) {
    throw new HttpError(400, "Video url does not belong to this partner");
  }

  await PartnerVideoView.updateOne(
    { userId: req.userId, partnerId },
    { $addToSet: { watchedUrls: url } },
    { upsert: true }
  );

  res.json({ success: true });
}

export async function toggleFavorite(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");

  const me = await User.findById(req.userId);
  if (!me) throw new HttpError(404, "User not found");

  const alreadyFavorited = me.favorites.some((id) => String(id) === partnerId);
  if (alreadyFavorited) {
    me.favorites = me.favorites.filter((id) => String(id) !== partnerId);
  } else {
    me.favorites.push(partner._id);
  }
  await me.save();

  res.json({ isFavorited: !alreadyFavorited });
}

export async function listFavorites(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(50, Number(req.query.limit) || 10);

  const me = await User.findById(req.userId).select("favorites");
  if (!me) throw new HttpError(404, "User not found");

  const total = me.favorites.length;
  const favoriteIds = [...me.favorites].reverse().slice((page - 1) * limit, page * limit);

  const partners = await Partner.find({ _id: { $in: favoriteIds } }).select(
    "name age bio selfieImageUrl languages isOnline isReal"
  );
  const partnerById = new Map(partners.map((p) => [String(p._id), p]));

  const busyPartnerIds = new Set(
    (
      await CallLog.find({
        partnerId: { $in: favoriteIds },
        status: { $in: ACTIVE_CALL_STATUSES },
      }).select("partnerId")
    ).map((c) => String(c.partnerId))
  );

  res.json({
    page,
    limit,
    total,
    profiles: favoriteIds
      .map((id) => partnerById.get(String(id)))
      .filter((p): p is NonNullable<typeof p> => !!p)
      .map((p) => ({
        id: p._id,
        name: p.name,
        age: p.age,
        bio: p.bio,
        selfieImageUrl: toAbsoluteMediaUrl(p.selfieImageUrl),
        languages: p.languages,
        isOnline: p.isOnline,
        isReal: p.isReal,
        isOnCall: busyPartnerIds.has(String(p._id)),
        isFavorited: true,
      })),
  });
}

export async function sayHello(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const me = await User.findById(req.userId).select("isGuest");
  if (!me) throw new HttpError(404, "User not found");
  if (me.isGuest) throw new HttpError(403, "Please log in to say hello");

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");

  if (await isBlocked(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");

  const conversation = await getOrCreateConversation(req.userId!, partnerId);
  const text = (req.body?.message as string | undefined)?.trim() || DEFAULT_GREETING;

  const { message } = await postMessage(String(conversation._id), { id: req.userId!, role: "user" }, text);

  broadcastNewMessage(req.userId!, partnerId, String(conversation._id), message);

  res.status(201).json({ conversationId: conversation._id, message });
}
