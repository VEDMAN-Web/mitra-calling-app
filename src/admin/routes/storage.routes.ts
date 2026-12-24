import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getAdminStorageUsage } from "../controllers/storage.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/storage:
 *   get:
 *     summary: How much Cloudflare R2 media storage is used
 *     description: Adds up the size of every file in the R2 bucket (images and videos). The answer is reused for 5 minutes, updatedAt says when it was counted.
 *     tags: [Admin Storage]
 *     responses:
 *       200:
 *         description: Total used bytes, file count and the same split by folder (biggest first)
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 usedBytes: { type: integer, example: 447160000 }
 *                 fileCount: { type: integer, example: 363 }
 *                 folders:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       name: { type: string, example: partnerPreviewClips }
 *                       files: { type: integer }
 *                       bytes: { type: integer }
 *                 updatedAt: { type: string, format: date-time }
 *       500:
 *         description: R2 is not configured, or Cloudflare could not be reached
 */
router.get("/storage", asyncHandler(getAdminStorageUsage));

export default router;
