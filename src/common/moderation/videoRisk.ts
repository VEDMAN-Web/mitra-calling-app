// How the risk of a whole video is worked out from the risk of its checked frames.
//
// One odd frame (a blurry close-up, a hand near the face) must not get a normal video rejected, while real explicit
// video shows up in many frames. So a video's risk is the risk of its Nth-highest frame (N = minFrames, default 2):
// it reaches the limit only when at least N frames do. The exception is a frame the model is very sure about
// (at least STRONG_FRAME_RISK, never below the limit itself): that one alone is enough.
export const STRONG_FRAME_RISK = 0.97;

export function strongFrameRisk(threshold: number): number {
  return Math.max(threshold, STRONG_FRAME_RISK);
}

// `scores` may be a partial list when checking stopped early; `totalFrames` is how many frames the video has in all,
// so a video with fewer frames than minFrames can still be judged on what it has.
export function videoRisk(scores: number[], totalFrames: number, minFrames: number, threshold: number): number {
  if (scores.length === 0) return 0;
  const sorted = [...scores].sort((a, b) => b - a);
  if (sorted[0] >= strongFrameRisk(threshold)) return sorted[0];
  const needed = Math.max(1, Math.min(minFrames, totalFrames));
  return sorted[Math.min(needed, sorted.length) - 1];
}

// True once the frames seen so far already decide the video is over the limit, so the rest need not be checked.
export function videoDecidedAlready(scores: number[], minFrames: number, threshold: number): boolean {
  const strong = strongFrameRisk(threshold);
  let hits = 0;
  for (const s of scores) {
    if (s >= strong) return true;
    if (s >= threshold) hits++;
  }
  return hits >= Math.max(1, minFrames);
}
