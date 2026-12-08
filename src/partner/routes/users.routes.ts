import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listUsers, getUser } from "../controllers/users.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/users:
 *   get:
 *     summary: List users
 *     description: Lists users with pagination and optional search by name.
 *     tags: [Partner Users]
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
 *         description: Case-insensitive text matched against the user's name.
 *     responses:
 *       200:
 *         description: Paginated list of users
 */
router.get("/users", asyncHandler(listUsers));

/**
 * @openapi
 * /partners/users/{id}:
 *   get:
 *     summary: Get a user's details
 *     description: Fetches a single user's public profile (name, avatar, bio, age).
 *     tags: [Partner Users]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the user.
 *     responses:
 *       200:
 *         description: User found
 *       400:
 *         description: Invalid user id
 *       404:
 *         description: User not found
 */
router.get("/users/:id", asyncHandler(getUser));

export default router;
