import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getLimits, updateLimits } from "../../shared/controllers/uploadLimits.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/upload-limits:
 *   get:
 *     summary: Get partner upload size limits
 *     description: Maximum size in MB for each kind of partner photo and video. Applies to uploads from both the partner app and the admin panel.
 *     tags: [Admin Upload Limits]
 *     responses:
 *       200:
 *         description: "{ uploadLimits: { profilePhotoMaxMb, galleryImageMaxMb, previewVideoMaxMb, profileVideoMaxMb, reelMaxMb } }"
 */
router.get("/upload-limits", asyncHandler(getLimits));

/**
 * @openapi
 * /admin/upload-limits:
 *   patch:
 *     summary: Change partner upload size limits
 *     description: Send only the limits to change. Each must be between 1 and 500 MB. Takes effect on the next upload.
 *     tags: [Admin Upload Limits]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               profilePhotoMaxMb: { type: number, example: 10 }
 *               galleryImageMaxMb: { type: number, example: 2 }
 *               previewVideoMaxMb: { type: number, example: 100 }
 *               profileVideoMaxMb: { type: number, example: 100 }
 *               reelMaxMb: { type: number, example: 50 }
 *     responses:
 *       200:
 *         description: Updated limits
 *       400:
 *         description: A value is out of range, or no limit was sent
 */
router.patch("/upload-limits", asyncHandler(updateLimits));

export default router;
