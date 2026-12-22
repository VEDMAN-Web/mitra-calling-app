import fs from "fs";
import { Request } from "express";
import { moderationConfig } from "../moderation/config";
import { scanUploadedFile } from "../moderation/moderation.service";
import { refreshModerationOverridesIfStale } from "../../shared/services/moderationSettings.service";
import { asyncHandler } from "../utils/asyncHandler";
import { HttpError } from "../utils/HttpError";

interface ModerateOptions {
  // Admin panel routes: only scanned when MODERATION_SCAN_ADMIN=true.
  admin?: boolean;
  // Multer field names that must not be scanned (e.g. ID documents).
  skipFields?: string[];
}

function collectFiles(req: Request): Express.Multer.File[] {
  const files: Express.Multer.File[] = [];
  if (req.file) files.push(req.file);
  const multi = req.files;
  if (Array.isArray(multi)) files.push(...multi);
  else if (multi) for (const group of Object.values(multi)) files.push(...group);
  return files;
}

async function removeAll(files: Express.Multer.File[]) {
  await Promise.all(files.map((f) => (f.path ? fs.promises.unlink(f.path).catch(() => {}) : undefined)));
}

// Put this right after the multer middleware of an upload route. If any uploaded image or video looks explicit, all
// files of the request are deleted from disk and the request ends with 422, before anything is sent to storage or saved.
export function moderateUploads(options: ModerateOptions = {}) {
  const skip = new Set(options.skipFields ?? []);
  return asyncHandler(async (req, _res, next) => {
    await refreshModerationOverridesIfStale(); // picks up what admin set in the panel (at most one query per 30 s)
    const cfg = moderationConfig();
    if (!cfg.enabled || (options.admin && !cfg.scanAdmin)) {
      next();
      return;
    }

    const files = collectFiles(req);
    for (const file of files) {
      if (skip.has(file.fieldname) || !file.path) continue;
      const result = await scanUploadedFile(file).catch(async (err) => {
        await removeAll(files);
        throw err;
      });
      if (result.flagged) {
        console.warn(`[moderation] rejected ${result.kind} field=${file.fieldname} score=${result.score.toFixed(3)}`);
        await removeAll(files);
        throw new HttpError(422, `This ${result.kind} is not allowed because it looks like explicit (18+) content`);
      }
    }
    next();
  });
}

export const moderateAdminUploads = moderateUploads({ admin: true });
export const moderateAppUploads = moderateUploads();
