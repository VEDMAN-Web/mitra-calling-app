import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listCallHistory } from "../../shared/controllers/calls.controller";
import { listCallEmojis } from "../../shared/controllers/callEmoji.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/calls/history:
 *   get:
 *     summary: List my call history (as a partner)
 *     description: Returns a paginated history of calls the authenticated partner has received.
 *     tags: [Partner Calls]
 *     parameters:
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [pending, ongoing, declined, completed, missed] }
 *         description: Only return calls with this status (used for the Calls filter)
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of calls per page.
 *     responses:
 *       200:
 *         description: Page of past calls
 *       400:
 *         description: status is not one of the allowed values
 */
router.get("/calls/history", asyncHandler(listCallHistory));

/**
 * @openapi
 * /partners/calls/emojis:
 *   get:
 *     summary: List active free emojis for live video calls
 *     description: Returns admin-configured free emojis available for partners to send during a real 2-way video call (0 diamonds).
 *     tags: [Partner Calls]
 *     responses:
 *       200:
 *         description: Active call emojis
 */
router.get("/calls/emojis", asyncHandler(listCallEmojis));

export default router;
