import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listCallHistory } from "../controllers/calls.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/calls:
 *   get:
 *     summary: List call history
 *     description: Lists user-partner video call logs with pagination, optionally filtered by user, partner, or status, for the admin panel's call history screen.
 *     tags: [Admin Calls]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of calls per page, capped at 100.
 *       - in: query
 *         name: userId
 *         schema: { type: string }
 *         description: MongoDB ObjectId of a user; restricts results to calls placed/received by this user.
 *       - in: query
 *         name: partnerId
 *         schema: { type: string }
 *         description: MongoDB ObjectId of a partner; restricts results to calls involving this partner.
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [pending, ongoing, declined, completed, missed] }
 *         description: Filters to calls with this status.
 *     responses:
 *       200:
 *         description: Paginated list of calls, each with the user and partner involved
 *       400:
 *         description: Invalid userId, partnerId, or status
 */
router.get("/calls", asyncHandler(listCallHistory));

export default router;
