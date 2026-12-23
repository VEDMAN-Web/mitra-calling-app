import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { IPartnerVideoView, PartnerVideoView } from "../../models/PartnerVideoView";
import { getRealPartnerUnarchiveMs } from "./callRate.service";

type ArchiveCheckPartner = {
  _id: Types.ObjectId;
  isReal?: boolean;
  videos?: string[];
};

function isUnarchiveDue(
  view: Pick<IPartnerVideoView, "videosExhaustedAt" | "updatedAt">,
  now: Date,
  unarchiveMs: number
): boolean {
  const archivedAt = view.videosExhaustedAt ?? view.updatedAt;
  if (!archivedAt) return false;
  return now.getTime() - archivedAt.getTime() >= unarchiveMs;
}

/**
 * Checks whether all of a partner's videos are watched for this user. For real partners
 * (isReal: true), once the configured unarchive duration (4h by default, editable in Admin)
 * has elapsed since archiving, clears her watched call-video URLs so she becomes unarchived.
 */
export async function resolvePartnerArchiveState(
  view: Pick<IPartnerVideoView, "_id" | "watchedUrls" | "videosExhaustedAt" | "updatedAt"> | null,
  partner: ArchiveCheckPartner,
  now: Date = new Date(),
  unarchiveMs?: number
): Promise<{ watchedSet: Set<string>; isArchived: boolean }> {
  const watchedSet = new Set(view?.watchedUrls ?? []);
  const videos = partner.videos ?? [];
  if (!view || videos.length === 0) {
    return { watchedSet, isArchived: false };
  }

  const allWatched = videos.every((url) => watchedSet.has(url));
  if (!allWatched) {
    return { watchedSet, isArchived: false };
  }

  if (partner.isReal) {
    const thresholdMs = unarchiveMs ?? (await getRealPartnerUnarchiveMs());
    if (isUnarchiveDue(view, now, thresholdMs)) {
      await PartnerVideoView.updateOne(
        { _id: view._id },
        { $pullAll: { watchedUrls: videos }, $unset: { videosExhaustedAt: "" } }
      );
      for (const url of videos) watchedSet.delete(url);
      return { watchedSet, isArchived: false };
    }
  }

  return { watchedSet, isArchived: true };
}

/**
 * Returns partner ObjectIds currently archived for this user (all videos[] watched, excluding
 * real partners whose unarchive window has expired and been reset).
 */
export async function getExhaustedPartnerIds(userId: string): Promise<Types.ObjectId[]> {
  const views = await PartnerVideoView.find({ userId }).select("partnerId watchedUrls videosExhaustedAt updatedAt");
  if (views.length === 0) return [];

  const [partners, unarchiveMs] = await Promise.all([
    Partner.find({ _id: { $in: views.map((v) => v.partnerId) } }).select("videos isReal"),
    getRealPartnerUnarchiveMs(),
  ]);
  const partnerById = new Map(partners.map((p) => [String(p._id), p]));
  const now = new Date();

  const exhausted: Types.ObjectId[] = [];
  for (const view of views) {
    const partner = partnerById.get(String(view.partnerId));
    if (!partner) continue;
    const { isArchived } = await resolvePartnerArchiveState(view, partner, now, unarchiveMs);
    if (isArchived) exhausted.push(partner._id);
  }
  return exhausted;
}

/**
 * Marks a partner video (or reel) as watched for a user, and records videosExhaustedAt once
 * every entry in partnerVideos[] has been watched.
 */
export async function recordPartnerVideoView(
  userId: Types.ObjectId | string,
  partnerId: Types.ObjectId | string,
  videoUrl: string,
  partnerVideos: string[] = []
): Promise<boolean> {
  const view = await PartnerVideoView.findOneAndUpdate(
    { userId, partnerId },
    { $addToSet: { watchedUrls: videoUrl } },
    { upsert: true, new: true }
  );

  const watched = new Set(view.watchedUrls ?? []);
  const allVideosWatched = partnerVideos.length > 0 && partnerVideos.every((url) => watched.has(url));
  if (allVideosWatched && !view.videosExhaustedAt) {
    await PartnerVideoView.updateOne({ _id: view._id }, { $set: { videosExhaustedAt: new Date() } });
  }
  return allVideosWatched;
}
