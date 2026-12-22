// Prints the moderation risk of any image or video, to try out a threshold on real samples.
// Risk = chance the image is "medium" or "high" (neutral < low < medium < high). Rejected when risk >= the limit.
// Usage: npx tsx tests/moderation-score.ts <file-or-folder> [more...]    (also: npm run moderation:score -- <file-or-folder>)
// A folder is expanded to the images/videos inside it (not sub-folders).
// A video is judged like the server does: it is rejected when at least MODERATION_VIDEO_MIN_FRAMES (default 2) checked frames
// reach the limit, or one frame is very sure (97%+). The line shows that deciding frame, plus how many frames reached the limit.
import fs from "fs";
import path from "path";
import { analyzeImage, ImageAnalysis } from "../src/common/moderation/nsfwModel";
import { extractFrames } from "../src/common/moderation/videoFrames";
import { strongFrameRisk } from "../src/common/moderation/videoRisk";
import { moderationConfig } from "../src/common/moderation/config";

const VIDEO = /\.(mp4|mov|m4v|webm|mkv|avi|3gp)$/i;
const MEDIA = /\.(jpe?g|jfif|pjpeg|png|webp|gif|bmp|tiff?|avif|mp4|mov|m4v|webm|mkv|avi|3gp)$/i;

function expand(args: string[]): string[] {
  return args.flatMap((a) =>
    fs.existsSync(a) && fs.statSync(a).isDirectory()
      ? fs.readdirSync(a).filter((f) => MEDIA.test(f)).sort().map((f) => path.join(a, f))
      : [a]
  );
}

interface Judged extends ImageAnalysis {
  framesOver?: number;
  framesChecked?: number;
}

async function analyze(file: string): Promise<Judged> {
  if (!VIDEO.test(file)) return analyzeImage(file);
  const cfg = moderationConfig();
  const frames = await extractFrames(file);
  try {
    const all: ImageAnalysis[] = [];
    for (const f of frames.files) all.push(await analyzeImage(f));
    all.sort((x, y) => y.risk - x.risk);
    const framesOver = all.filter((a) => a.risk >= cfg.videoThreshold).length;
    const needed = Math.max(1, Math.min(cfg.videoMinFrames, all.length));
    // The frame that decides the video: the strongest if it is very sure, otherwise the Nth highest.
    const deciding = all[0].risk >= strongFrameRisk(cfg.videoThreshold) ? all[0] : all[needed - 1];
    return { ...deciding, framesOver, framesChecked: all.length };
  } finally {
    await frames.cleanup();
  }
}

(async () => {
  const files = expand(process.argv.slice(2));
  if (files.length === 0) {
    console.log("Usage: npx tsx tests/moderation-score.ts <image-or-video-or-folder> [...]");
    process.exit(1);
  }
  const cfg = moderationConfig();
  let rejected = 0;
  for (const f of files) {
    const a = await analyze(f);
    const limit = VIDEO.test(f) ? cfg.videoThreshold : cfg.threshold;
    const reject = a.risk >= limit;
    if (reject) rejected++;
    const [n, l, m, h] = a.probs.map((p) => Math.round(p * 100));
    console.log(
      `risk ${(a.risk * 100).toFixed(0).padStart(3)}%  ${reject ? "REJECT" : "allow "}  (limit ${Math.round(limit * 100)}%)  ` +
        `neutral ${n}% low ${l}% medium ${m}% high ${h}%` +
        (a.framesChecked ? `  [${a.framesOver}/${a.framesChecked} frames over the limit]` : "") +
        `  ${path.basename(f)}`
    );
  }
  console.log(`\n${rejected} of ${files.length} would be rejected`);
  process.exit(0);
})();
