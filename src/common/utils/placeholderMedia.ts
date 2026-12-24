// Test media put on partners by the seed scripts. It never shows the partner, so users must not see it.
// Files uploaded in the admin panel or the partner app have other names.

const STOCK_PREVIEW = /\/[0-9a-f]{24}-preview\.mp4$/;

/** Blank grey clips ("dummy-reel-<partner id>-1.mp4"). */
export function isPlaceholderReel(url: string): boolean {
  return url.includes("/dummy-reel-");
}

/** Stock adverts ("<partner id>-preview.mp4") count as no preview: the apps then show the photo. */
export function realPreviewUrl(url?: string): string | undefined {
  return url && !STOCK_PREVIEW.test(url) ? url : undefined;
}
