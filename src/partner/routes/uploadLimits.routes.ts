import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getLimits } from "../../shared/controllers/uploadLimits.controller";

const router = Router();

/**
 * @openapi
 * /partners/upload-limits:
 *   get:
 *     summary: Get upload size limits
 *     description: Maximum size in MB for each kind of photo and video. Admin can change them, so read them from here instead of hardcoding, and check the file size before uploading.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: "{ uploadLimits: { profilePhotoMaxMb, galleryImageMaxMb, previewVideoMaxMb, profileVideoMaxMb, reelMaxMb } }"
 */
router.get("/upload-limits", requirePartnerAuth, asyncHandler(getLimits));

export default router;
