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
import { isPlaceholderReel, realPreviewUrl } from "../../common/utils/placeholderMedia";
import { recordPartnerVideoView } from "../../shared/services/partnerArchive.service";

const DEFAULT_GREETING = "Hey! Nice to meet you 😊";
const ACTIVE_CALL_STATUSES: CallStatus[] = ["pending", "ongoing"];

function toAbsoluteUrls(paths?: string[]): string[] | undefined {
  return paths?.map((p) => toAbsoluteMediaUrl(p)!);
}

export async function getExcludedPartnerIds(userId: string): Promise<Types.ObjectId[]> {
  const [blockedPartnerIds, hiddenPartners] = await Promise.all([
    blockedPartnerIdsOf(userId),
    Partner.find({ isHidden: true }).select("_id"),
  ]);
  return [...blockedPartnerIds, ...hiddenPartners.map((p) => p._id)];
}

export async function listDiscoverFeed(req: Request, res: Response) {
  const limit = Math.min(50, Number(req.query.limit) || 10);

  const me = await User.findById(req.userId).select("favorites");
  const favorites = new Set((me?.favorites || []).map((id) => String(id)));

  const excludedPartnerIds = await getExcludedPartnerIds(String(req.userId));

  const filter: Record<string, unknown> = { verificationStatus: "approved" };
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
        isCloudVideo: { $ne: true },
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
      previewUrl: realPreviewUrl(p.previewUrl),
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

  const partner = await Partner.findOne({
    _id: partnerId,
    verificationStatus: "approved",
    isHidden: { $ne: true },
  }).select(
    "name age bio avatarUrl assets selfieImageUrl previewUrl reels languages isOnline isReal createdAt"
  );
  if (!partner) throw new HttpError(404, "Partner not found");

  const activeCall = await CallLog.exists({
    partnerId: partner._id,
    status: { $in: ACTIVE_CALL_STATUSES },
    isCloudVideo: { $ne: true },
  });
  const isOnCall = !!activeCall;

  res.json({
    profile: {
      id: partner._id,
      name: partner.name,
      age: partner.age,
      bio: partner.bio,
      avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl),
      assets: toAbsoluteUrls(partner.assets),
      selfieImageUrl: toAbsoluteMediaUrl(partner.selfieImageUrl),
      previewUrl: realPreviewUrl(partner.previewUrl),
      reels: toAbsoluteUrls((partner.reels ?? []).filter((url) => !isPlaceholderReel(url))) ?? [],
      languages: partner.languages,
      isOnline: partner.isOnline,
      isReal: partner.isReal,
      isOnCall,
      allVideosWatched: false,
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
    isHidden: { $ne: true },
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

  type ReelItem = {
    partnerId: unknown;
    name: string;
    age?: number;
    avatarUrl?: string;
    reelUrl: string;
    reelIndex: number;
    isFavorited: boolean;
  };

  // Collect every unwatched, non-placeholder reel per partner (preserving each partner's own order).
  const buckets: { partnerKey: string; items: ReelItem[]; cursor: number }[] = [];

  for (const partner of candidates) {
    const partnerKey = String(partner._id);
    const watched = watchedByPartner.get(partnerKey);
    const partnerReels = partner.reels as string[];
    const items: ReelItem[] = [];

    for (let reelIndex = 0; reelIndex < partnerReels.length; reelIndex++) {
      const reelUrl = partnerReels[reelIndex];
      if (watched?.has(reelUrl) || isPlaceholderReel(reelUrl)) continue;
      items.push({
        partnerId: partner._id,
        name: partner.name,
        age: partner.age,
        avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl),
        reelUrl,
        reelIndex,
        isFavorited: favorites.has(partnerKey),
      });
    }

    if (items.length > 0) {
      buckets.push({ partnerKey, items, cursor: 0 });
    }
  }

  // Interleave reels across partners so the same partner never appears back-to-back
  // (picks randomly among partners with the most remaining reels, excluding the previous partner when possible).
  const reels: ReelItem[] = [];
  let lastPartnerKey: string | null = null;

  while (reels.length < limit) {
    const available = buckets.filter((b) => b.cursor < b.items.length);
    if (available.length === 0) break;

    const pool = available.filter((b) => b.partnerKey !== lastPartnerKey);
    const eligible = pool.length > 0 ? pool : available;

    let maxRemaining = 0;
    for (const b of eligible) {
      const remaining = b.items.length - b.cursor;
      if (remaining > maxRemaining) maxRemaining = remaining;
    }
    const top = eligible.filter((b) => b.items.length - b.cursor === maxRemaining);
    const picked = top[Math.floor(Math.random() * top.length)];

    reels.push(picked.items[picked.cursor]);
    picked.cursor += 1;
    lastPartnerKey = picked.partnerKey;
  }

  res.json({ limit, reels });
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

  await recordPartnerVideoView(String(req.userId), partnerId, url, partner.videos ?? []);

  res.json({ success: true });
}

export async function toggleFavorite(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");
  if (partner.isHidden) throw new HttpError(403, "Partner is not available");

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

  const excludedIds = new Set((await getExcludedPartnerIds(String(req.userId))).map(String));
  const visibleFavorites = [...me.favorites].reverse().filter((id) => !excludedIds.has(String(id)));
  const total = visibleFavorites.length;
  const favoriteIds = visibleFavorites.slice((page - 1) * limit, page * limit);

  const partners = await Partner.find({ _id: { $in: favoriteIds } }).select(
    "name age bio selfieImageUrl languages isOnline isReal"
  );
  const partnerById = new Map(partners.map((p) => [String(p._id), p]));

  const busyPartnerIds = new Set(
    (
      await CallLog.find({
        partnerId: { $in: favoriteIds },
        status: { $in: ACTIVE_CALL_STATUSES },
        isCloudVideo: { $ne: true },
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
  if (partner.isHidden) throw new HttpError(403, "Partner is not available");

  if (await isBlocked(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");

  const conversation = await getOrCreateConversation(req.userId!, partnerId);
  const text = (req.body?.message as string | undefined)?.trim() || DEFAULT_GREETING;

  const { message } = await postMessage(String(conversation._id), { id: req.userId!, role: "user" }, text);

  broadcastNewMessage(req.userId!, partnerId, String(conversation._id), message);

  res.status(201).json({ conversationId: conversation._id, message });
}
