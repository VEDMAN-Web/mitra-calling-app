// Unit checks for the admin-editable moderation settings: body validation and "admin beats .env beats default".
// Run with: npx tsx tests/moderationSettings.unit.ts
import assert from "assert";
import { parseModerationSettingsPatch } from "../src/common/utils/moderationSettings";
import { moderationConfig, moderationEnvDefaults } from "../src/common/moderation/config";
import { setModerationOverrides } from "../src/common/moderation/overrides";
import { HttpError } from "../src/common/utils/HttpError";
import { videoDecidedAlready, videoRisk } from "../src/common/moderation/videoRisk";
import { createLimiter } from "../src/common/moderation/limiter";
import { errorHandler } from "../src/common/middleware/errorHandler";
import { cachedScore, clearScoreCache, hashFile, rememberScore } from "../src/common/moderation/scoreCache";
import fs from "fs";
import os from "os";
import path from "path";

function rejects(body: unknown, message: string, label: string) {
  assert.throws(
    () => parseModerationSettingsPatch(body),
    (err: unknown) => err instanceof HttpError && err.status === 400 && err.message.includes(message),
    label
  );
  console.log(`PASS ${label}`);
}

// --- validation
assert.deepStrictEqual(parseModerationSettingsPatch({ threshold: 0.85, enabled: true }), { threshold: 0.85, enabled: true });
console.log("PASS valid partial update keeps only the sent fields");
assert.deepStrictEqual(parseModerationSettingsPatch({ videoThreshold: null, scanAdmin: null }), { videoThreshold: null, scanAdmin: null });
console.log("PASS null clears a field");
assert.deepStrictEqual(parseModerationSettingsPatch({ threshold: 1 }), { threshold: 1 });
console.log("PASS 1 is the highest allowed limit");

rejects(null, "object", "null body rejected");
rejects([], "object", "array body rejected");
rejects({}, "at least one", "empty body rejected");
rejects({ treshold: 0.8 }, "Unknown field", "typo in field name rejected");
rejects({ threshold: 0 }, "above 0", "0 rejected (it would reject every upload)");
rejects({ threshold: -0.2 }, "above 0", "negative limit rejected");
rejects({ threshold: 1.2 }, "above 0", "limit above 1 rejected");
rejects({ videoThreshold: "0.8" }, "number", "limit sent as a string rejected");
rejects({ threshold: Number.NaN }, "number", "NaN rejected");
rejects({ enabled: "yes" }, "true or false", "enabled must be a boolean");
rejects({ scanAdmin: 1 }, "true or false", "scanAdmin must be a boolean");

// --- precedence: admin panel > .env > built-in default
const saved = { ...process.env };
for (const k of ["MODERATION_ENABLED", "MODERATION_THRESHOLD", "MODERATION_VIDEO_THRESHOLD", "MODERATION_SCAN_ADMIN"]) delete process.env[k];
setModerationOverrides({});

let c = moderationConfig();
assert.strictEqual(c.enabled, true);
assert.strictEqual(c.threshold, 0.8);
assert.strictEqual(c.videoThreshold, 0.8);
assert.strictEqual(c.scanAdmin, false);
console.log("PASS defaults: on, 0.8 / 0.8, admin uploads not scanned");

process.env.MODERATION_THRESHOLD = "0.7";
c = moderationConfig();
assert.strictEqual(c.threshold, 0.7);
assert.strictEqual(c.videoThreshold, 0.7);
process.env.MODERATION_VIDEO_THRESHOLD = "0.9";
assert.strictEqual(moderationConfig().videoThreshold, 0.9);
console.log("PASS .env overrides the default (video follows image unless set)");

setModerationOverrides({ threshold: 0.6 });
c = moderationConfig();
assert.strictEqual(c.threshold, 0.6, "admin image limit beats .env");
assert.strictEqual(c.videoThreshold, 0.6, "admin image limit also drives videos, even when .env has a video limit");
console.log("PASS admin image limit beats .env, and videos follow it");

setModerationOverrides({ threshold: 0.6, videoThreshold: 0.95 });
assert.strictEqual(moderationConfig().videoThreshold, 0.95);
console.log("PASS admin video limit beats everything for videos");

setModerationOverrides({ enabled: false, scanAdmin: true });
c = moderationConfig();
assert.strictEqual(c.enabled, false);
assert.strictEqual(c.scanAdmin, true);
console.log("PASS admin can switch the check off and switch admin-upload scanning on");

assert.deepStrictEqual(moderationEnvDefaults(), { enabled: true, threshold: 0.7, videoThreshold: 0.9, scanAdmin: false });
console.log("PASS defaults shown to admin ignore the admin overrides");

setModerationOverrides({});
process.env = saved;

// --- video rule: needs minFrames frames over the limit, or one very sure frame
const T = 0.8;
assert.strictEqual(videoRisk([0.1, 0.2, 0.84, 0.3], 4, 2, T), 0.3, "one odd frame does not decide a video");
assert.ok(videoRisk([0.1, 0.9, 0.84, 0.3], 4, 2, T) >= T, "two frames over the limit reject the video");
assert.ok(videoRisk([0.2, 0.98, 0.1, 0.1], 4, 2, T) >= T, "one very sure frame (97%+) is enough");
assert.ok(videoRisk([0.2, 0.9, 0.1], 3, 1, T) >= T, "minFrames=1 means a single frame decides");
assert.ok(videoRisk([0.9], 1, 2, T) >= T, "a video with fewer frames than minFrames is judged on its frames");
assert.strictEqual(videoRisk([], 0, 2, T), 0);
assert.strictEqual(videoDecidedAlready([0.9, 0.1], 2, T), false);
assert.strictEqual(videoDecidedAlready([0.9, 0.85], 2, T), true);
assert.strictEqual(videoDecidedAlready([0.975], 2, T), true);
assert.strictEqual(videoDecidedAlready([0.975], 2, 0.99), false, "the sure-frame line is never below the limit");
console.log("PASS video rule: 2 frames over the limit, or one 97%+ frame, rejects; one odd frame does not");

// --- score cache and machine-based defaults
(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "mod-cache-"));
  const a = path.join(dir, "a.bin"), b = path.join(dir, "b.bin"), c = path.join(dir, "c.bin");
  fs.writeFileSync(a, "same content"); fs.writeFileSync(b, "same content"); fs.writeFileSync(c, "other content");
  assert.strictEqual(await hashFile(a), await hashFile(b), "same content, same hash (file name does not matter)");
  assert.notStrictEqual(await hashFile(a), await hashFile(c));
  clearScoreCache();
  assert.strictEqual(cachedScore("k"), undefined);
  rememberScore("k", 0.42);
  assert.strictEqual(cachedScore("k"), 0.42);
  for (let i = 0; i < 400; i++) rememberScore(`x${i}`, i / 1000);
  assert.strictEqual(cachedScore("k"), undefined, "oldest entries are dropped past the size limit");
  assert.strictEqual(cachedScore("x399"), 0.399);
  clearScoreCache();
  try { fs.rmSync(dir, { recursive: true, force: true }); } catch { /* Windows may keep the folder briefly */ }
  console.log("PASS score cache: same content is remembered, old entries are dropped");

  const savedEnv = { ...process.env };
  delete process.env.MODERATION_THREADS; delete process.env.MODERATION_CONCURRENCY;
  const auto = moderationConfig();
  assert.ok(auto.threads >= 1 && auto.concurrency >= 1 && auto.concurrency <= 2, "automatic defaults are sane");
  assert.ok(auto.threads <= Math.max(1, os.cpus().length), "never more threads than cores");
  process.env.MODERATION_THREADS = "3"; process.env.MODERATION_CONCURRENCY = "5";
  assert.strictEqual(moderationConfig().threads, 3, ".env overrides the automatic threads");
  assert.strictEqual(moderationConfig().concurrency, 5, ".env overrides the automatic concurrency");
  process.env = savedEnv;
  console.log("PASS threads / concurrency: automatic from CPU cores, .env wins");
  // --- lines: first come first served, a full line refuses at once
  const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));
  const order: string[] = [];
  const lane = createLimiter(1, 2, () => new HttpError(429, "busy", 30));
  const job = (name: string, ms: number) => lane(async () => { order.push(`${name}-start`); await wait(ms); order.push(`${name}-end`); return name; });
  const j1 = job("a", 60), j2 = job("b", 10), j3 = job("c", 10);
  await assert.rejects(job("d", 10), (e: unknown) => e instanceof HttpError && e.status === 429 && e.retryAfterSec === 30, "a 4th upload is refused when 1 runs and 2 wait");
  assert.deepStrictEqual(await Promise.all([j1, j2, j3]), ["a", "b", "c"]);
  assert.deepStrictEqual(order, ["a-start", "a-end", "b-start", "b-end", "c-start", "c-end"], "one at a time, in arrival order");
  assert.strictEqual(await job("e", 1), "e", "the line works again after it empties");
  const slowLane = createLimiter(1, 0, () => new HttpError(429, "busy"));
  const fastLane = createLimiter(1, 0, () => new HttpError(429, "busy"));
  const slow = slowLane(() => wait(80));
  assert.strictEqual(await fastLane(async () => "photo"), "photo", "a photo is not held up by a video in the other line");
  await slow;
  console.log("PASS lines: arrival order, full line refuses with 429, photo and video lines are separate");

  let header = "", code = 0, body: unknown;
  const res = { setHeader: (k: string, v: string) => { if (k === "Retry-After") header = v; }, status(c: number) { code = c; return this; }, json(b: unknown) { body = b; } };
  errorHandler(new HttpError(429, "busy", 45), {} as never, res as never, (() => {}) as never);
  assert.ok(code === 429 && header === "45" && (body as { message: string }).message === "busy", "429 carries a Retry-After header");
  console.log("PASS 429 answer has Retry-After");
  console.log("ALL MODERATION SETTINGS CHECKS PASSED");
})().catch((e) => { console.error(e); process.exit(1); });
