import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { uploadPartnerDocs, uploadPartnerPreviewVideo, uploadPartnerVideos, uploadPartnerAssets, uploadPartnerReel, uploadPartnerAvatar } from "../../config/upload";
import { moderateAppUploads } from "../../common/middleware/moderateUploads";
import { getMe, updateMe, deleteMe, uploadPreviewVideo, uploadVideo, uploadAsset, deleteAsset, uploadReel, deleteReel, submitVerification, getVideos, deletePreviewVideo, deleteVideo } from "../controllers/profile.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/me:
 *   get:
 *     summary: Get my partner profile
 *     description: Returns the authenticated partner's own profile, including verification status.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: Current partner profile
 */
router.get("/me", asyncHandler(getMe));

/**
 * @openapi
 * /partners/me:
 *   patch:
 *     summary: Edit my partner profile (display name, age, languages, bio, avatar, phone, email)
 *     description: Updates one or more of the authenticated partner's editable profile fields. Omitted fields are left unchanged.
 *     tags: [Partner Profile]
 *     requestBody:
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "New display name shown to users." }
 *               age: { type: number, minimum: 18, description: "Partner's age; must be at least 18." }
 *               languages: { type: array, items: { type: string }, description: "Languages this partner speaks." }
 *               bio: { type: string, description: "Short bio shown on the partner's profile." }
 *               avatar: { type: string, format: binary, description: "Profile photo file - uploaded and stored, served back as avatarUrl" }
 *               phone: { type: string, description: "New phone number; rejected with 409 if already used by another account." }
 *               email: { type: string, description: "New email address; rejected with 409 if already used by another account." }
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "New display name shown to users." }
 *               age: { type: number, minimum: 18, description: "Partner's age; must be at least 18." }
 *               languages: { type: array, items: { type: string }, description: "Languages this partner speaks." }
 *               bio: { type: string, description: "Short bio shown on the partner's profile." }
 *               avatarUrl: { type: string, description: "Direct URL to use as the avatar instead of uploading a file." }
 *               phone: { type: string, description: "New phone number; rejected with 409 if already used by another account." }
 *               email: { type: string, description: "New email address; rejected with 409 if already used by another account." }
 *     responses:
 *       200:
 *         description: Updated profile
 *       409:
 *         description: Phone or email already in use
 */
router.patch("/me", uploadPartnerAvatar.single("avatar"), moderateAppUploads, asyncHandler(updateMe));

/**
 * @openapi
 * /partners/me:
 *   delete:
 *     summary: Delete my account
 *     description: Permanently deletes the authenticated partner's account, removes their uploaded files (avatar, selfie, ID document, gallery images, preview video, videos, reels), and invalidates the bearer token used in this request. This cannot be undone.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: Account deleted
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 success: { type: boolean }
 *       404:
 *         description: Partner not found
 */
router.delete("/me", asyncHandler(deleteMe));

/**
 * @openapi
 * /partners/me/preview-video:
 *   post:
 *     summary: Upload my preview video
 *     description: Uploads a short preview video clip to cloud storage and saves the resulting playback link as previewUrl. Any previously uploaded preview video is deleted from cloud storage.
 *     tags: [Partner Profile]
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
 */
router.post("/me/preview-video", uploadPartnerPreviewVideo.single("previewVideo"), moderateAppUploads, asyncHandler(uploadPreviewVideo));

/**
 * @openapi
 * /partners/me/preview-video:
 *   delete:
 *     summary: Delete my preview video
 *     description: Clears previewUrl and deletes the file from cloud storage.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: Preview video deleted
 *       404:
 *         description: Partner not found, or has no preview video
 */
router.delete("/me/preview-video", asyncHandler(deletePreviewVideo));

/**
 * @openapi
 * /partners/me/videos:
 *   get:
 *     summary: Get my videos
 *     description: >
 *       Returns the preview video, profile videos and reels. The position of an item in videos or reels (0-based) is
 *       the index used by the matching DELETE endpoint.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: My videos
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
router.get("/me/videos", asyncHandler(getVideos));

/**
 * @openapi
 * /partners/me/videos:
 *   post:
 *     summary: Upload one profile video
 *     description: Uploads one video to cloud storage (size limit set by admin, default 100MB) and adds it to the partner's videos list. Existing videos are kept. Partners can upload any number of videos, one at a time.
 *     tags: [Partner Profile]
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
 */
router.post("/me/videos", uploadPartnerVideos.single("video"), moderateAppUploads, asyncHandler(uploadVideo));

/**
 * @openapi
 * /partners/me/videos/{index}:
 *   delete:
 *     summary: Delete one profile video
 *     description: Removes the video at the given position (0-based, in upload order) and deletes it from cloud storage.
 *     tags: [Partner Profile]
 *     parameters:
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
router.delete("/me/videos/:index", asyncHandler(deleteVideo));

/**
 * @openapi
 * /partners/me/assets:
 *   post:
 *     summary: Upload one gallery image
 *     description: Adds one image to the partner's gallery (up to 5 total, size limit set by admin, default 2MB). Upload one at a time; call this repeatedly to build up the gallery.
 *     tags: [Partner Profile]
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
 */
router.post("/me/assets", uploadPartnerAssets.single("asset"), moderateAppUploads, asyncHandler(uploadAsset));

/**
 * @openapi
 * /partners/me/assets/{index}:
 *   delete:
 *     summary: Delete one gallery image
 *     description: Removes the gallery image at the given position (0-based, in upload order). Requires at least 3 gallery images to remain.
 *     tags: [Partner Profile]
 *     parameters:
 *       - in: path
 *         name: index
 *         required: true
 *         schema: { type: integer, minimum: 0 }
 *     responses:
 *       200:
 *         description: Gallery image deleted
 *       400:
 *         description: Invalid asset index, or at least 3 gallery images are required
 *       404:
 *         description: Partner or asset not found
 */
router.delete("/me/assets/:index", asyncHandler(deleteAsset));

/**
 * @openapi
 * /partners/me/reels:
 *   post:
 *     summary: Upload a reel
 *     description: Uploads one short reel video to cloud storage (size limit set by admin, default 50MB) and adds it to the partner's reels list. The local temp file is removed once the upload to cloud storage completes. Partners can upload any number of reels, one at a time.
 *     tags: [Partner Profile]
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
 */
router.post("/me/reels", uploadPartnerReel.single("reel"), moderateAppUploads, asyncHandler(uploadReel));

/**
 * @openapi
 * /partners/me/reels/{index}:
 *   delete:
 *     summary: Delete one reel
 *     description: Removes the reel at the given position (0-based, in upload order) and deletes it from cloud storage.
 *     tags: [Partner Profile]
 *     parameters:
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
router.delete("/me/reels/:index", asyncHandler(deleteReel));

/**
 * @openapi
 * /partners/verification:
 *   post:
 *     summary: Submit ID + selfie for verification
 *     description: Uploads an ID document image and a selfie image for identity verification. Status becomes in_review. An admin must approve via POST /admin/partners/{id}/approve. Returns 409 if the partner is already approved.
 *     tags: [Partner Profile]
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [idType, idImage, selfieImage]
 *             properties:
 *               idType: { type: string, enum: [aadhaar, driving_licence, passport, voter_id], description: "Type of government ID document being uploaded." }
 *               age: { type: number, description: "Partner's age; saved to her profile if provided." }
 *               name: { type: string, description: "Display name" }
 *               idImage: { type: string, format: binary }
 *               selfieImage: { type: string, format: binary }
 *     responses:
 *       201:
 *         description: Verification submitted, status is now in_review
 *       409:
 *         description: Already verified
 */
router.post(
  "/verification",
  uploadPartnerDocs.fields([
    { name: "idImage", maxCount: 1 },
    { name: "selfieImage", maxCount: 1 },
  ]),
  asyncHandler(submitVerification)
);

export default router;
