import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { moderateAdminUploads } from "../../common/middleware/moderateUploads";
import { uploadUserImage } from "../../config/upload";
import { listUsers, getUser, createUser, updateUser, deleteUser } from "../controllers/users.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/users:
 *   get:
 *     summary: List users
 *     description: Lists users with pagination and optional search (name/phone/email).
 *     tags: [Admin Users]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of users per page, capped at 100.
 *       - in: query
 *         name: search
 *         schema: { type: string }
 *         description: Case-insensitive text matched against name, phone and email.
 *     responses:
 *       200:
 *         description: Paginated list of users
 */
router.get("/users", asyncHandler(listUsers));

/**
 * @openapi
 * /admin/users/{id}:
 *   get:
 *     summary: Get a user by id
 *     description: Fetches a single user's full profile, used by the admin panel's user detail screen.
 *     tags: [Admin Users]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the user.
 *     responses:
 *       200:
 *         description: User found
 *       404:
 *         description: User not found
 */
router.get("/users/:id", asyncHandler(getUser));

/**
 * @openapi
 * /admin/users:
 *   post:
 *     summary: Create a user
 *     description: Lets an admin manually create a user account from the admin panel, e.g. for testing or support purposes, instead of going through the app's own signup flow.
 *     tags: [Admin Users]
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [name]
 *             properties:
 *               name: { type: string, description: "User's display name." }
 *               phone: { type: string, description: "User's phone number; must be unique if provided." }
 *               email: { type: string, description: "User's email address; must be unique if provided." }
 *               age: { type: number, description: "User's age." }
 *               bio: { type: string, description: "Short bio shown on the user's profile." }
 *               diamondBalance: { type: number, description: "Starting diamond balance to credit this user." }
 *               image: { type: string, format: binary, description: "Profile image file - uploaded and stored, served back as imageUrl" }
 *     responses:
 *       201:
 *         description: User created
 *       400:
 *         description: name is required
 *       409:
 *         description: Phone or email already in use
 */
router.post("/users", uploadUserImage.single("image"), moderateAdminUploads, asyncHandler(createUser));

/**
 * @openapi
 * /admin/users/{id}:
 *   patch:
 *     summary: Update a user
 *     description: Updates one or more of a user's fields. Omitted fields are left unchanged.
 *     tags: [Admin Users]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the user to update.
 *     requestBody:
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             properties:
 *               name: { type: string, description: "User's display name." }
 *               phone: { type: string, description: "User's phone number; must be unique if provided." }
 *               email: { type: string, description: "User's email address; must be unique if provided." }
 *               age: { type: number, description: "User's age." }
 *               bio: { type: string, description: "Short bio shown on the user's profile." }
 *               diamondBalance: { type: number, description: "New diamond balance for this user; overwrites the current balance." }
 *               image: { type: string, format: binary, description: "Profile image file - replaces the existing one" }
 *     responses:
 *       200:
 *         description: Updated user
 *       404:
 *         description: User not found
 *       409:
 *         description: Phone or email already in use
 */
router.patch("/users/:id", uploadUserImage.single("image"), moderateAdminUploads, asyncHandler(updateUser));

/**
 * @openapi
 * /admin/users/{id}:
 *   delete:
 *     summary: Delete a user
 *     description: Permanently removes a user's account and deletes their uploaded profile image.
 *     tags: [Admin Users]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the user to delete.
 *     responses:
 *       200:
 *         description: User deleted
 *       404:
 *         description: User not found
 */
router.delete("/users/:id", asyncHandler(deleteUser));

export default router;
