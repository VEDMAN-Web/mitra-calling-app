import { Router } from "express";
import { requireAuth, requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { uploadUserImage } from "../../config/upload";
import { moderateAppUploads } from "../../common/middleware/moderateUploads";
import { getMe, updateMe, deleteMe, getUserById } from "../controllers/profile.controller";

const router = Router();

/**
 * @openapi
 * /users/me:
 *   get:
 *     summary: Get my profile
 *     description: Returns the authenticated user's own profile.
 *     tags: [Users]
 *     responses:
 *       200:
 *         description: Current user profile
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 user: { $ref: '#/components/schemas/User' }
 *                 totalFavorites: { type: integer, description: "Number of partners the user has favorited" }
 */
router.get("/me", requireUserAuth, asyncHandler(getMe));

/**
 * @openapi
 * /users/me:
 *   patch:
 *     summary: Edit my profile
 *     description: Updates one or more of the authenticated user's editable profile fields. Omitted fields are left unchanged.
 *     tags: [Users]
 *     requestBody:
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "New display name" }
 *               age: { type: number, minimum: 18, description: "New age in years; must be 18 or older" }
 *               bio: { type: string, description: "New bio text" }
 *               avatarUrl: { type: string, description: "Set a preset avatar URL directly (alternative to uploading an image file)" }
 *               image: { type: string, format: binary, description: "Profile image file - uploaded and stored, served back as imageUrl" }
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "New display name" }
 *               age: { type: number, minimum: 18, description: "New age in years; must be 18 or older" }
 *               bio: { type: string, description: "New bio text" }
 *               avatarUrl: { type: string, description: "Set a preset avatar URL directly" }
 *     responses:
 *       200:
 *         description: Updated profile
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 user: { $ref: '#/components/schemas/User' }
 */
router.patch("/me", requireUserAuth, uploadUserImage.single("image"), moderateAppUploads, asyncHandler(updateMe));

/**
 * @openapi
 * /users/me:
 *   delete:
 *     summary: Delete my account
 *     description: Permanently deletes the authenticated user's account and invalidates the bearer token used in this request. This cannot be undone.
 *     tags: [Users]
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
 *         description: User not found
 */
router.delete("/me", requireUserAuth, asyncHandler(deleteMe));

/**
 * @openapi
 * /users/{id}:
 *   get:
 *     summary: Get a user's public profile (e.g. a partner looking up who's calling/chatting)
 *     description: Returns another user's public profile by id. Accessible to any authenticated actor (user or partner).
 *     tags: [Users]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: The user's _id to look up
 *     responses:
 *       200:
 *         description: Public profile
 *       404:
 *         description: User not found
 */
router.get("/:id", requireAuth, asyncHandler(getUserById));

export default router;
