import express, { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { moderateAdminUploads } from "../../common/middleware/moderateUploads";
import {
  uploadPartnerAvatar,
  uploadPartnersCsv,
  uploadPartnerAssets,
  uploadPartnerPreviewVideo,
  uploadPartnerVideos,
  uploadPartnerReel,
  uploadStagedMedia,
  uploadMediaChunk,
} from "../../config/upload";

const partnerAvatarField = uploadPartnerAvatar.fields([{ name: "avatar", maxCount: 1 }]);
import {
  listPendingPartners,
  approvePartner,
  rejectPartner,
  listPartners,
  getPartner,
  getPartnerVideos,
  createPartner,
  bulkImportPartners,
  addPartnerAsset,
  addPartnerPreviewVideo,
  addPartnerVideo,
  reorderPartnerVideos,
  prepareStagedMedia,
  initChunkedPrepare,
  appendPrepareChunk,
  finishChunkedPrepare,
  getPrepareJobStatus,
  cancelPrepareJob,
  streamStagedMedia,
  cancelStagedMedia,
  commitStagedMedia,
  exportAllMediaZip,
  addPartnerReel,
  deletePartnerAvatar,
  deletePartnerAsset,
  deletePartnerPreviewVideo,
  deletePartnerVideo,
  deletePartnerReel,
  updatePartner,
  deletePartner,
} from "../controllers/partners.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/partners:
 *   get:
 *     summary: List partners
 *     description: Lists partners with pagination, optional search (name/phone/email) and filters.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of partners per page, capped at 100.
 *       - in: query
 *         name: search
 *         schema: { type: string }
 *         description: Case-insensitive text matched against name, phone and email.
 *       - in: query
 *         name: verificationStatus
 *         schema: { type: string, enum: [not_submitted, in_review, approved, rejected] }
 *         description: Filters to partners with this verification status.
 *       - in: query
 *         name: isOnline
 *         schema: { type: boolean }
 *         description: Filters to partners currently online (true) or offline (false).
 *     responses:
 *       200:
 *         description: Paginated list of partners
 */
router.get("/partners", asyncHandler(listPartners));

/**
 * @openapi
 * /admin/partners/pending:
 *   get:
 *     summary: List partners awaiting verification review
 *     description: Lists partners whose verificationStatus is in_review, awaiting an admin's approve/reject decision.
 *     tags: [Admin Partners]
 *     responses:
 *       200:
 *         description: Partners with verificationStatus = in_review
 *       401:
 *         description: Invalid or expired token
 */
router.get("/partners/pending", asyncHandler(listPendingPartners));

/**
 * @openapi
 * /admin/partners/{id}:
 *   get:
 *     summary: Get a partner by id
 *     description: Fetches a single partner's full profile, used by the admin panel's partner detail screen.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Partner found
 *       404:
 *         description: Partner not found
 */
router.get("/partners/:id", asyncHandler(getPartner));

/**
 * @openapi
 * /admin/partners/{id}/videos:
 *   get:
 *     summary: Get a partner's videos
 *     description: >
 *       Returns the preview video, profile videos and reels. The position of an item in videos or reels (0-based) is
 *       the index used by the matching DELETE endpoint.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: The partner's videos
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 previewUrl: { type: string, nullable: true }
 *                 videos: { type: array, items: { type: string } }
 *                 reels: { type: array, items: { type: string } }
 *       404:
 *         description: Partner not found
 */
router.get("/partners/:id/videos", asyncHandler(getPartnerVideos));

/**
 * @openapi
 * /admin/partners:
 *   post:
 *     summary: Create a partner
 *     description: >
 *       Lets an admin onboard a partner directly from the admin panel, bypassing the partner app's own signup/verification
 *       flow. Useful for manually adding partners recruited offline. Only basic profile fields and an avatar can be set
 *       here; add gallery images, a preview video, profile videos or reels afterwards via their own dedicated endpoints
 *       (POST /admin/partners/{id}/assets, /preview-video, /videos, /reels).
 *     tags: [Admin Partners]
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [name]
 *             properties:
 *               name: { type: string, description: "Partner's display name." }
 *               phone: { type: string, description: "Partner's phone number; must be unique if provided." }
 *               email: { type: string, description: "Partner's email address; must be unique if provided." }
 *               age: { type: number, description: "Partner's age." }
 *               languages: { type: array, items: { type: string }, description: "Languages the partner speaks." }
 *               bio: { type: string, description: "Short bio shown on the partner's profile." }
 *               avatar: { type: string, format: binary, description: "Profile photo" }
 *     responses:
 *       201:
 *         description: Partner created
 *       400:
 *         description: name is required
 *       409:
 *         description: Phone or email already in use
 */
router.post("/partners", partnerAvatarField, moderateAdminUploads, asyncHandler(createPartner));

/**
 * @openapi
 * /admin/partners/bulk:
 *   post:
 *     summary: Bulk-create partners from a CSV file
 *     description: >
 *       Creates one partner per CSV row. Columns are matched case-insensitively; all are optional except name.
 *       Media fields (avatarUrl/imageUrl, selfieUrl, previewUrl, videos, reels) must be URLs the server can fetch;
 *       each one is downloaded and re-uploaded to this project's own R2 storage, and the resulting storage
 *       URL is what gets saved - the source URL itself is never stored. videos and reels cells can hold multiple
 *       source URLs separated by "|" (pipe). Supported columns: name (required), phone, email, age, languages
 *       (pipe-separated), bio, avatarUrl (or imageUrl), selfieUrl, previewUrl, videos, reels. Rows that fail (missing
 *       name, duplicate phone/email, an unreachable media url, etc.) are skipped and reported in errors; valid rows
 *       are still created.
 *     tags: [Admin Partners]
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [file]
 *             properties:
 *               file: { type: string, format: binary, description: "CSV file, up to 5MB." }
 *     responses:
 *       201:
 *         description: Import finished (some rows may have failed; see errors)
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 created: { type: integer }
 *                 failed: { type: integer }
 *                 partners:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       row: { type: integer }
 *                       id: { type: string }
 *                       name: { type: string }
 *                 errors:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       row: { type: integer }
 *                       error: { type: string }
 *       400:
 *         description: file is required, or is not a valid CSV
 */
router.post("/partners/bulk", uploadPartnersCsv.single("file"), asyncHandler(bulkImportPartners));

/**
 * @openapi
 * /admin/partners/{id}/assets:
 *   post:
 *     summary: Add one gallery image
 *     description: Adds one image to the partner's gallery (up to 5 total, size limit set by admin, default 2MB).
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [asset]
 *             properties:
 *               asset: { type: string, format: binary, description: "One gallery image, size limit set by admin, default 2MB." }
 *     responses:
 *       201:
 *         description: Gallery image added
 *       400:
 *         description: asset file is required, already has 5 gallery images, is not an image, or exceeds the size limit
 *       404:
 *         description: Partner not found
 */
router.post("/partners/:id/assets", uploadPartnerAssets.single("asset"), moderateAdminUploads, asyncHandler(addPartnerAsset));

/**
 * @openapi
 * /admin/partners/{id}/avatar:
 *   delete:
 *     summary: Delete the partner's profile photo
 *     description: Clears avatarUrl and deletes the image from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Profile photo deleted
 *       404:
 *         description: Partner not found, or has no profile photo
 */
router.delete("/partners/:id/avatar", asyncHandler(deletePartnerAvatar));

/**
 * @openapi
 * /admin/partners/{id}/assets/{index}:
 *   delete:
 *     summary: Delete one gallery image
 *     description: Removes the gallery image at the given position (0-based, in upload order) and deletes it from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *       - in: path
 *         name: index
 *         required: true
 *         schema: { type: integer, minimum: 0 }
 *     responses:
 *       200:
 *         description: Gallery image deleted
 *       400:
 *         description: Invalid asset index
 *       404:
 *         description: Partner not found
 */
router.delete("/partners/:id/assets/:index", asyncHandler(deletePartnerAsset));

/**
 * @openapi
 * /admin/partners/{id}/preview-video:
 *   post:
 *     summary: Add/replace the partner's preview video
 *     description: Uploads a short preview video clip to cloud storage and saves it as previewUrl. Any previously uploaded preview video is deleted from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [previewVideo]
 *             properties:
 *               previewVideo: { type: string, format: binary, description: "Video clip; replaces any existing preview video." }
 *     responses:
 *       201:
 *         description: Preview video uploaded
 *       400:
 *         description: previewVideo file is required
 *       404:
 *         description: Partner not found
 */
router.post("/partners/:id/preview-video", uploadPartnerPreviewVideo.single("previewVideo"), moderateAdminUploads, asyncHandler(addPartnerPreviewVideo));

/**
 * @openapi
 * /admin/partners/{id}/preview-video:
 *   delete:
 *     summary: Delete the partner's preview video
 *     description: Clears previewUrl and deletes the file from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Preview video deleted
 *       404:
 *         description: Partner not found, or has no preview video
 */
router.delete("/partners/:id/preview-video", asyncHandler(deletePartnerPreviewVideo));

/**
 * @openapi
 * /admin/partners/{id}/videos:
 *   post:
 *     summary: Add one profile video
 *     description: Adds one video to the partner's videos list (size limit set by admin, default 100MB), stored in cloud storage. Partners can have any number of videos, added one at a time.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [video]
 *             properties:
 *               video: { type: string, format: binary, description: "Profile video clip, size limit set by admin, default 100MB." }
 *     responses:
 *       201:
 *         description: Video added
 *       400:
 *         description: video file is required, is not a video, or exceeds the size limit
 *       404:
 *         description: Partner not found
 */
router.post("/partners/:id/videos", uploadPartnerVideos.single("video"), moderateAdminUploads, asyncHandler(addPartnerVideo));

/**
 * @openapi
 * /admin/partners/{id}/videos/reorder:
 *   put:
 *     summary: Reorder a partner's profile videos
 *     description: Replaces the order of videos[] with the exact same URLs (e.g. to move a video to index 0 so it plays first in calls).
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [videos]
 *             properties:
 *               videos: { type: array, items: { type: string } }
 *     responses:
 *       200:
 *         description: Reordered partner videos
 */
router.put("/partners/:id/videos/reorder", asyncHandler(reorderPartnerVideos));

/**
 * @openapi
 * /admin/media/prepare:
 *   post:
 *     summary: Stage and optionally compress a video before uploading to R2
 *     description: Accepts a raw video, optionally compresses it full length (max 720x1280, 24fps, CRF 28, denoise, AAC 96k, faststart), stores it temporarily, and returns size/duration/resolution metadata for confirmation before R2 upload.
 *     tags: [Admin Partners]
 *     responses:
 *       201:
 *         description: Staged video summary
 */
router.post("/media/prepare", uploadStagedMedia.single("file"), asyncHandler(prepareStagedMedia));
router.post("/media/prepare/init", asyncHandler(initChunkedPrepare));
router.post(
  "/media/prepare/chunk",
  express.raw({ type: "application/octet-stream", limit: "8mb" }),
  uploadMediaChunk.single("chunk"),
  asyncHandler(appendPrepareChunk)
);
router.post("/media/prepare/finish", asyncHandler(finishChunkedPrepare));
router.get("/media/prepare/status/:jobId", asyncHandler(getPrepareJobStatus));
router.delete("/media/prepare/status/:jobId", asyncHandler(cancelPrepareJob));
router.get("/media/staged/:token", asyncHandler(streamStagedMedia));
router.delete("/media/staged/:token", asyncHandler(cancelStagedMedia));
router.post("/partners/:id/media/commit", asyncHandler(commitStagedMedia));
router.get("/media/export", asyncHandler(exportAllMediaZip));

/**
 * @openapi
 * /admin/partners/{id}/videos/{index}:
 *   delete:
 *     summary: Delete one profile video
 *     description: Removes the video at the given position (0-based, in upload order) and deletes it from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *       - in: path
 *         name: index
 *         required: true
 *         schema: { type: integer, minimum: 0 }
 *     responses:
 *       200:
 *         description: Video deleted
 *       400:
 *         description: Invalid video index
 *       404:
 *         description: Partner not found
 */
router.delete("/partners/:id/videos/:index", asyncHandler(deletePartnerVideo));

/**
 * @openapi
 * /admin/partners/{id}/reels:
 *   post:
 *     summary: Add one reel
 *     description: Uploads one short reel video to cloud storage (size limit set by admin, default 50MB) and adds it to the partner's reels list. Partners can have any number of reels, added one at a time.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [reel]
 *             properties:
 *               reel: { type: string, format: binary, description: "Reel video clip, size limit set by admin, default 50MB." }
 *     responses:
 *       201:
 *         description: Reel added
 *       400:
 *         description: reel file is required, is not a video, or exceeds the size limit
 *       404:
 *         description: Partner not found
 */
router.post("/partners/:id/reels", uploadPartnerReel.single("reel"), moderateAdminUploads, asyncHandler(addPartnerReel));

/**
 * @openapi
 * /admin/partners/{id}/reels/{index}:
 *   delete:
 *     summary: Delete one reel
 *     description: Removes the reel at the given position (0-based, in upload order) and deletes it from cloud storage.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *       - in: path
 *         name: index
 *         required: true
 *         schema: { type: integer, minimum: 0 }
 *     responses:
 *       200:
 *         description: Reel deleted
 *       400:
 *         description: Invalid reel index
 *       404:
 *         description: Partner not found
 */
router.delete("/partners/:id/reels/:index", asyncHandler(deletePartnerReel));

/**
 * @openapi
 * /admin/partners/{id}:
 *   patch:
 *     summary: Update a partner
 *     description: >
 *       Updates one or more of a partner's basic fields. Omitted fields are left unchanged. Gallery images, preview
 *       video, profile videos and reels are managed via their own dedicated endpoints (POST/DELETE
 *       /admin/partners/{id}/assets, POST/DELETE /admin/partners/{id}/preview-video, /videos,
 *       POST/DELETE /admin/partners/{id}/reels), not here.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner to update.
 *     requestBody:
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "Partner's display name." }
 *               phone: { type: string, description: "Partner's phone number; must be unique if provided." }
 *               email: { type: string, description: "Partner's email address; must be unique if provided." }
 *               age: { type: number, description: "Partner's age." }
 *               languages: { type: array, items: { type: string }, description: "Languages the partner speaks; replaces the existing list." }
 *               bio: { type: string, description: "Short bio shown on the partner's profile." }
 *               isOnline: { type: boolean, description: "Admin override of the partner's online/offline status." }
 *               isHidden: { type: boolean, description: "When true, hides this partner from the user app (Discover, Reels, Favorites, calls) without changing approval status." }
 *               avatar: { type: string, format: binary, description: "Profile photo - replaces the existing one" }
 *     responses:
 *       200:
 *         description: Updated partner
 *       404:
 *         description: Partner not found
 *       409:
 *         description: Phone or email already in use
 */
router.patch("/partners/:id", partnerAvatarField, moderateAdminUploads, asyncHandler(updatePartner));

/**
 * @openapi
 * /admin/partners/{id}:
 *   delete:
 *     summary: Delete a partner
 *     description: Permanently removes a partner's account and deletes their uploaded avatar, gallery images, preview video and profile videos.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner to delete.
 *     responses:
 *       200:
 *         description: Partner deleted
 *       404:
 *         description: Partner not found
 */
router.delete("/partners/:id", asyncHandler(deletePartner));

/**
 * @openapi
 * /admin/partners/{id}/approve:
 *   post:
 *     summary: Approve a partner's verification
 *     description: Sets the partner's verificationStatus to approved, making them eligible to appear in the Discover feed and go online. Also sets isReal to true if the partner signed herself up via the partner app (partners the admin added directly stay isReal=false).
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner to approve.
 *     responses:
 *       200:
 *         description: Partner approved
 */
router.post("/partners/:id/approve", asyncHandler(approvePartner));

/**
 * @openapi
 * /admin/partners/{id}/reject:
 *   post:
 *     summary: Reject a partner's verification
 *     description: Sets the partner's verificationStatus to rejected with an optional reason, which is shown back to the partner.
 *     tags: [Admin Partners]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner to reject.
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               reason: { type: string, description: "Why verification was rejected; shown back to the partner. Defaults to 'Not specified' if omitted." }
 *     responses:
 *       200:
 *         description: Partner rejected
 */
router.post("/partners/:id/reject", asyncHandler(rejectPartner));

export default router;
