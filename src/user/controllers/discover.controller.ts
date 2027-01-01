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

export async function getHiddenPartnerIds(): Promise<Types.ObjectId[]> {
  const hiddenPartners = await Partner.find({ isHidden: true }).select("_id");
  return hiddenPartners.map((p) => p._id);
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
  const blocked = await isBlockedByUser(partnerId, req.userId!);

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
      isBlocked: blocked,
      createdAt: partner.createdAt,
    },
  });
}

// Deterministic 32-bit FNV-1a hash so per-user/session page shuffling stays consistent across page calls.
function hashSeed(input: string): number {
  let hash = 2166136261;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return hash >>> 0;
}

export async function listReelsFeed(req: Request, res: Response) {
  const limit = Math.min(50, Math.max(1, Number(req.query.limit) || 10));
  const hasPageParam = req.query.page !== undefined && String(req.query.page).trim() !== "";
  const page = hasPageParam ? Math.max(1, Math.floor(Number(req.query.page) || 1)) : 1;
  const customSeed = typeof req.query.seed === "string" ? req.query.seed.trim() : "";

  const me = await User.findById(req.userId).select("favorites");
  const favorites = new Set((me?.favorites || []).map((id) => String(id)));

  const blockedPartnerIds = await blockedPartnerIdsOf(String(req.userId));

  const filter: Record<string, unknown> = {
    verificationStatus: "approved",
    isHidden: { $ne: true },
    reels: { $exists: true, $not: { $size: 0 } },
  };
  if (blockedPartnerIds.length) filter._id = { $nin: blockedPartnerIds };

  const candidates = await Partner.find(filter)
    .select("name age avatarUrl reels")
    .sort({ _id: 1 })
    .lean();

  const views = await PartnerVideoView.find({
    userId: req.userId,
    partnerId: { $in: candidates.map((p) => p._id) },
  })
    .select("partnerId watchedUrls")
    .lean();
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

  // When `page` is passed, seed deterministically per user (or caller-supplied seed) so shuffling
  // pages 1..totalPages never repeats reels across pages. Without `page`, keep each call fresh.
  const seedKey = hasPageParam
    ? customSeed || String(req.userId)
    : `${String(req.userId)}:${Date.now()}:${Math.random()}`;

  // Collect every unwatched, non-placeholder reel per partner.
  const buckets: { partnerKey: string; rank: number; items: ReelItem[] }[] = [];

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
      items.sort((a, b) => hashSeed(`${seedKey}:${a.reelUrl}`) - hashSeed(`${seedKey}:${b.reelUrl}`));
      buckets.push({ partnerKey, rank: hashSeed(`${seedKey}:${partnerKey}`), items });
    }
  }

  buckets.sort((a, b) => a.rank - b.rank);

  // Round-robin across shuffled partner buckets so every partner appears once before any repeats,
  // and avoid placing the same partner at the boundary between rounds.
  const interleaved: ReelItem[] = [];
  let maxReelsPerPartner = 0;
  for (const b of buckets) {
    if (b.items.length > maxReelsPerPartner) maxReelsPerPartner = b.items.length;
  }

  let lastPartnerKey: string | null = null;
  for (let round = 0; round < maxReelsPerPartner; round++) {
    const roundBuckets = buckets.filter((b) => round < b.items.length);
    if (roundBuckets.length > 1 && String(roundBuckets[0].partnerKey) === lastPartnerKey) {
      const first = roundBuckets.shift()!;
      roundBuckets.push(first);
    }
    for (const b of roundBuckets) {
      interleaved.push(b.items[round]);
      lastPartnerKey = b.partnerKey;
    }
  }

  const total = interleaved.length;
  const totalPages = total > 0 ? Math.ceil(total / limit) : 0;
  const start = (page - 1) * limit;
  const reels = start < total ? interleaved.slice(start, start + limit) : [];
  const hasMore = hasPageParam ? page < totalPages : total > reels.length;

  res.json({ page, limit, total, totalPages, hasMore, reels });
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

  // Blocked partners stay in favorites and are flagged; only hidden ones are left out.
  const excludedIds = new Set((await getHiddenPartnerIds()).map(String));
  const blockedIds = new Set((await blockedPartnerIdsOf(String(req.userId))).map(String));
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
        isBlocked: blockedIds.has(String(p._id)),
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
