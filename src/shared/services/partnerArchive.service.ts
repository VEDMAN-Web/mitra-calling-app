import { Types } from "mongoose";
import { IPartnerVideoView, PartnerVideoView } from "../../models/PartnerVideoView";

export interface NextPartnerVideo {
  videoUrl: string;
  shouldResetWatched: boolean;
  remainingVideos: number;
}

/**
 * Selects the next video in a partner's `videos[]` array for this user.
 * Never archives the partner (for both `isReal: true` and `isReal: false`): once every
 * entry in `videos[]` has been watched, loops back to `videos[0]` and signals the caller
 * to reset this cycle's watched call-video URLs (preserving unrelated reel URLs).
 */
export function selectNextPartnerVideo(
  view: Pick<IPartnerVideoView, "watchedUrls"> | null,
  videos: string[],
  options?: { allowLoop?: boolean }
): NextPartnerVideo | null {
  if (videos.length === 0) return null;

  const watchedSet = new Set(view?.watchedUrls ?? []);
  const unwatched = videos.filter((url) => !watchedSet.has(url));

  if (unwatched.length === 0) {
    if (options?.allowLoop === false) return null;
    return {
      videoUrl: videos[0],
      shouldResetWatched: true,
      remainingVideos: videos.length,
    };
  }

  const remaining = unwatched.length - 1;
  return {
    videoUrl: unwatched[0],
    shouldResetWatched: false,
    remainingVideos: remaining > 0 || options?.allowLoop === false ? remaining : videos.length,
  };
}

/**
 * Partner archiving is disabled for both real (`isReal: true`) and non-real (`isReal: false`)
 * partners. Videos loop from the first entry once all have been watched.
 */
export async function getExhaustedPartnerIds(_userId: string): Promise<Types.ObjectId[]> {
  return [];
}

/**
 * Marks a partner video (or reel) as watched for a user. When restarting a video loop
 * (`resetCycle: true`), clears `partnerVideos` from `watchedUrls` (keeping unrelated reels)
 * and unsets any legacy `videosExhaustedAt` timestamp before recording `videoUrl`.
 */
export async function recordPartnerVideoView(
  userId: Types.ObjectId | string,
  partnerId: Types.ObjectId | string,
  videoUrl: string,
  partnerVideos: string[] = [],
  options?: { resetCycle?: boolean }
): Promise<boolean> {
  if (options?.resetCycle && partnerVideos.length > 0) {
    await PartnerVideoView.updateOne(
      { userId, partnerId },
      { $pullAll: { watchedUrls: partnerVideos }, $unset: { videosExhaustedAt: "" } }
    );
  }

  const view = await PartnerVideoView.findOneAndUpdate(
    { userId, partnerId },
    { $addToSet: { watchedUrls: videoUrl }, $unset: { videosExhaustedAt: "" } },
    { upsert: true, new: true }
  );

  const watched = new Set(view.watchedUrls ?? []);
  return partnerVideos.length > 0 && partnerVideos.every((url) => watched.has(url));
}
