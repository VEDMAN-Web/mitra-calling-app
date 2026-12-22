import * as ort from "onnxruntime-node";
import sharp from "sharp";
import { moderationConfig } from "./config";

// Freepik/nsfw_image_detector (MIT, see assets/nsfw/NOTICE.md), exported to ONNX and int8-quantised.
// Input: the whole image squashed to RGB 448x448, normalised with the CLIP mean/std.
// Output: 4 logits in the order neutral, low, medium, high (low = swimwear-type, medium = very revealing, high = explicit).
const SIZE = 448;
const MEAN = [0.48145466, 0.4578275, 0.40821073];
const STD = [0.26862954, 0.26130258, 0.27577711];

export const LEVELS = ["neutral", "low", "medium", "high"] as const;

export interface ImageAnalysis {
  // Probability (0-1) of each level, same order as LEVELS.
  probs: number[];
  // The number moderation compares with the threshold: P(medium) + P(high).
  risk: number;
  // The single most likely level.
  level: (typeof LEVELS)[number];
}

let sessionPromise: Promise<ort.InferenceSession> | null = null;

function getSession(): Promise<ort.InferenceSession> {
  if (!sessionPromise) {
    const cfg = moderationConfig();
    sessionPromise = ort.InferenceSession
      .create(cfg.modelPath, {
        executionProviders: ["cpu"],
        intraOpNumThreads: cfg.threads,
        interOpNumThreads: 1,
        graphOptimizationLevel: "all",
      })
      .catch((err) => {
        sessionPromise = null; // allow a retry on the next upload
        throw err;
      });
  }
  return sessionPromise;
}

// Loads the model up front so the first upload is not slow and a missing/broken model file shows in the startup log.
export async function preloadNsfwModel(): Promise<void> {
  await getSession();
}

// Decodes any image sharp understands (path or buffer) into one normalised CHW float tensor.
async function buildTensor(input: string | Buffer): Promise<Float32Array> {
  const { data: rgb, info } = await sharp(input, { failOn: "error" })
    .rotate() // honour EXIF orientation (phone photos)
    .flatten({ background: "#ffffff" }) // transparency -> white
    .resize({ width: SIZE, height: SIZE, fit: "fill", kernel: "cubic" })
    .toColourspace("srgb")
    .removeAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true });

  if (info.channels !== 3 || info.width !== SIZE || info.height !== SIZE) {
    throw new Error(`unexpected decoded image ${info.width}x${info.height}x${info.channels}`);
  }

  const plane = SIZE * SIZE;
  const out = new Float32Array(3 * plane);
  for (let c = 0; c < 3; c++) {
    const scale = 1 / (255 * STD[c]);
    const shift = -MEAN[c] / STD[c];
    const base = c * plane;
    for (let p = 0; p < plane; p++) out[base + p] = rgb[p * 3 + c] * scale + shift;
  }
  return out;
}

function softmax(logits: ArrayLike<number>): number[] {
  let max = -Infinity;
  for (let i = 0; i < LEVELS.length; i++) max = Math.max(max, logits[i]);
  const exps = Array.from({ length: LEVELS.length }, (_, i) => Math.exp(logits[i] - max));
  const sum = exps.reduce((a, b) => a + b, 0);
  return exps.map((e) => e / sum);
}

export async function analyzeImage(input: string | Buffer): Promise<ImageAnalysis> {
  const session = await getSession();
  const tensor = await buildTensor(input);
  const out = await session.run({ [session.inputNames[0]]: new ort.Tensor("float32", tensor, [1, 3, SIZE, SIZE]) });
  const probs = softmax(out[session.outputNames[0]].data as Float32Array);
  const top = probs.indexOf(Math.max(...probs));
  return { probs, risk: probs[2] + probs[3], level: LEVELS[top] };
}

// The risk number (0-1) of one image: how likely it is "medium" or "high".
export async function classifyImage(input: string | Buffer): Promise<number> {
  return (await analyzeImage(input)).risk;
}
