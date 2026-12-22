// Unit checks for self-hosted upload moderation (image + video). Run with: npx tsx tests/moderation.unit.ts
// Uses only synthetic files, so it proves the pipeline works (decode, crops, model, frames, middleware, fail-safe),
// not the model's accuracy on real explicit content.
import assert from "assert";
import { execFileSync } from "child_process";
import fs from "fs";
import os from "os";
import path from "path";
import sharp from "sharp";
import ffmpegPath from "ffmpeg-static";
import { scanUploadedFile } from "../src/common/moderation/moderation.service";
import { classifyImage } from "../src/common/moderation/nsfwModel";
import { moderateUploads } from "../src/common/middleware/moderateUploads";
import { HttpError } from "../src/common/utils/HttpError";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "mod-unit-"));
const pass = (label: string) => console.log(`PASS ${label}`);

async function makeImages() {
  const noise = Buffer.alloc(300 * 200 * 3);
  for (let i = 0; i < noise.length; i++) noise[i] = (i * 37 + (i >> 3)) & 255;
  const p = (n: string) => path.join(tmp, n);
  await sharp(noise, { raw: { width: 300, height: 200, channels: 3 } }).jpeg().toFile(p("wide.jpg"));
  await sharp(noise, { raw: { width: 200, height: 300, channels: 3 } }).png().toFile(p("tall.png"));
  await sharp(noise, { raw: { width: 300, height: 200, channels: 3 } }).grayscale().png().toFile(p("gray.png"));
  await sharp({ create: { width: 64, height: 64, channels: 4, background: { r: 255, g: 0, b: 0, alpha: 0.4 } } }).png().toFile(p("alpha.png"));
  await sharp({ create: { width: 8, height: 8, channels: 3, background: "#808080" } }).webp().toFile(p("tiny.webp"));
  await sharp({ create: { width: 4000, height: 3000, channels: 3, background: "#336699" } }).jpeg().toFile(p("big.jpg"));
  fs.writeFileSync(p("notes.txt"), "hello, not an image");
  return p;
}

function fakeReq(file: { path: string; mimetype: string; fieldname: string }) {
  return { file: { ...file, originalname: "x", size: 1 } } as never;
}

function runMiddleware(mw: ReturnType<typeof moderateUploads>, req: never): Promise<unknown> {
  return new Promise((resolve) => mw(req, {} as never, (err?: unknown) => resolve(err)));
}

async function main() {
  const p = await makeImages();

  // --- fail-safe first: broken model path (the model session is only cached after it loads successfully)
  const realModel = process.env.MODERATION_MODEL_PATH;
  process.env.MODERATION_MODEL_PATH = path.join(tmp, "missing.onnx");
  process.env.MODERATION_FAIL_OPEN = "true";
  const open = await scanUploadedFile({ path: p("wide.jpg"), mimetype: "image/jpeg" });
  assert.deepStrictEqual(open, { kind: "skipped", score: 0, flagged: false });
  pass("broken model + failOpen -> upload allowed, not flagged");

  process.env.MODERATION_FAIL_OPEN = "false";
  await assert.rejects(
    scanUploadedFile({ path: p("wide.jpg"), mimetype: "image/jpeg" }),
    (e: unknown) => e instanceof HttpError && e.status === 503
  );
  pass("broken model + failOpen=false -> 503");
  delete process.env.MODERATION_FAIL_OPEN;
  if (realModel === undefined) delete process.env.MODERATION_MODEL_PATH;
  else process.env.MODERATION_MODEL_PATH = realModel;

  // --- images of many shapes/formats all produce a valid probability
  for (const name of ["wide.jpg", "tall.png", "gray.png", "alpha.png", "tiny.webp", "big.jpg"]) {
    const score = await classifyImage(p(name));
    assert.ok(Number.isFinite(score) && score >= 0 && score <= 1, `${name} score ${score}`);
    console.log(`     ${name}: nsfw=${score.toFixed(4)}`);
  }
  pass("jpg / png / grayscale / transparent / tiny / 12MP images all classify");

  const res = await scanUploadedFile({ path: p("wide.jpg"), mimetype: "image/jpeg" });
  assert.strictEqual(res.kind, "image");
  assert.strictEqual(res.flagged, false);
  pass("neutral synthetic image is not flagged at default threshold");

  // mimetype is not trusted: an image sent as octet-stream is still scanned, a text file is skipped
  const sniffed = await scanUploadedFile({ path: p("wide.jpg"), mimetype: "application/octet-stream" });
  assert.strictEqual(sniffed.kind, "image");
  const text = await scanUploadedFile({ path: p("notes.txt"), mimetype: "application/octet-stream" });
  assert.strictEqual(text.kind, "skipped");
  pass("renamed image is sniffed and scanned, non-media file is skipped");

  // --- video: build a 7s clip and check frames are extracted and scored
  const video = p("clip.mp4");
  execFileSync(ffmpegPath as string, ["-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=size=320x568:rate=15", "-t", "7", "-pix_fmt", "yuv420p", video]);
  const v = await scanUploadedFile({ path: video, mimetype: "video/mp4" });
  assert.strictEqual(v.kind, "video");
  assert.ok(Number.isFinite(v.score) && v.score >= 0 && v.score <= 1);
  assert.strictEqual(v.flagged, false);
  const leftovers = fs.readdirSync(os.tmpdir()).filter((f) => f.startsWith("mitra-mod-"));
  assert.strictEqual(leftovers.length, 0, "frame temp folders must be cleaned up");
  pass(`video is checked frame by frame (nsfw=${v.score.toFixed(4)}) and temp frames are removed`);

  // --- middleware
  process.env.MODERATION_THRESHOLD = "0"; // everything counts as explicit
  process.env.MODERATION_VIDEO_THRESHOLD = "0";
  const doomed = p("doomed.jpg");
  fs.copyFileSync(p("wide.jpg"), doomed);
  const err = await runMiddleware(moderateUploads(), fakeReq({ path: doomed, mimetype: "image/jpeg", fieldname: "image" }));
  assert.ok(err instanceof HttpError && err.status === 422, "flagged upload -> 422");
  assert.ok(!fs.existsSync(doomed), "flagged file is deleted from disk");
  pass("flagged upload ends with 422 and the file is deleted");

  const idDoc = p("id.jpg");
  fs.copyFileSync(p("wide.jpg"), idDoc);
  const skippedErr = await runMiddleware(moderateUploads({ skipFields: ["idImage"] }), fakeReq({ path: idDoc, mimetype: "image/jpeg", fieldname: "idImage" }));
  assert.strictEqual(skippedErr, undefined);
  assert.ok(fs.existsSync(idDoc));
  pass("skipFields (ID documents) are never scanned");

  const adminFile = p("admin.jpg");
  fs.copyFileSync(p("wide.jpg"), adminFile);
  const adminErr = await runMiddleware(moderateUploads({ admin: true }), fakeReq({ path: adminFile, mimetype: "image/jpeg", fieldname: "avatar" }));
  assert.strictEqual(adminErr, undefined);
  process.env.MODERATION_SCAN_ADMIN = "true";
  const adminErr2 = await runMiddleware(moderateUploads({ admin: true }), fakeReq({ path: adminFile, mimetype: "image/jpeg", fieldname: "avatar" }));
  assert.ok(adminErr2 instanceof HttpError && adminErr2.status === 422);
  delete process.env.MODERATION_SCAN_ADMIN;
  pass("admin uploads are skipped by default and scanned when MODERATION_SCAN_ADMIN=true");

  process.env.MODERATION_ENABLED = "false";
  const offFile = p("off.jpg");
  fs.copyFileSync(p("wide.jpg"), offFile);
  const offErr = await runMiddleware(moderateUploads(), fakeReq({ path: offFile, mimetype: "image/jpeg", fieldname: "image" }));
  assert.strictEqual(offErr, undefined);
  delete process.env.MODERATION_ENABLED;
  pass("MODERATION_ENABLED=false switches the check off");
  delete process.env.MODERATION_THRESHOLD;
  delete process.env.MODERATION_VIDEO_THRESHOLD;
}

main()
  .then(() => console.log("ALL MODERATION CHECKS PASSED"))
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => {
    try {
      fs.rmSync(tmp, { recursive: true, force: true });
    } catch {
      // Windows can keep a just-read image locked for a moment; the OS temp folder is cleaned up later anyway.
    }
  });
