import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { uploadPartnerMedia } from "../../config/upload";

const partnerMediaFields = uploadPartnerMedia.fields([
  { name: "avatar", maxCount: 1 },
  { name: "assets", maxCount: 5 },
  { name: "previewVideo", maxCount: 1 },
  { name: "videos", maxCount: 3 },
]);
import {
  listPendingPartners,
  approvePartner,
  rejectPartner,
  listPartners,
  getPartner,
  createPartner,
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
 *       - in: query
 *         name: isVip
 *         schema: { type: boolean }
 *         description: Filters to VIP partners (true) or non-VIP partners (false).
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
 * /admin/partners:
 *   post:
 *     summary: Create a partner
 *     description: Lets an admin onboard a partner directly from the admin panel, bypassing the partner app's own signup/verification flow. Useful for manually adding partners recruited offline.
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
 *               isVip: { type: boolean, description: "Marks the partner as a VIP partner." }
 *               avatar: { type: string, format: binary, description: "Profile photo" }
 *               assets: { type: array, items: { type: string, format: binary }, description: "Gallery images, up to 5" }
 *               previewVideo: { type: string, format: binary, description: "Short preview clip, stored in Google Drive" }
 *               videos: { type: array, items: { type: string, format: binary }, description: "Profile videos, up to 3, stored in Google Drive" }
 *     responses:
 *       201:
 *         description: Partner created
 *       400:
 *         description: name is required, or more than 5 assets / 3 videos were sent
 *       409:
 *         description: Phone or email already in use
 */
router.post("/partners", partnerMediaFields, asyncHandler(createPartner));

/**
 * @openapi
 * /admin/partners/{id}:
 *   patch:
 *     summary: Update a partner
 *     description: Updates one or more of a partner's fields. Omitted fields are left unchanged.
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
 *               isVip: { type: boolean, description: "Marks the partner as a VIP partner." }
 *               isOnline: { type: boolean, description: "Admin override of the partner's online/offline status." }
 *               avatar: { type: string, format: binary, description: "Profile photo - replaces the existing one" }
 *               assets: { type: array, items: { type: string, format: binary }, description: "Gallery images, up to 5 - replaces the existing set" }
 *               previewVideo: { type: string, format: binary, description: "Short preview clip - replaces the existing one, stored in Google Drive" }
 *               videos: { type: array, items: { type: string, format: binary }, description: "Profile videos, up to 3 - replaces the existing set, stored in Google Drive" }
 *     responses:
 *       200:
 *         description: Updated partner
 *       404:
 *         description: Partner not found
 *       409:
 *         description: Phone or email already in use
 */
router.patch("/partners/:id", partnerMediaFields, asyncHandler(updatePartner));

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
 *     description: Sets the partner's verificationStatus to approved, making them eligible to appear in the Discover feed and go online.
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
