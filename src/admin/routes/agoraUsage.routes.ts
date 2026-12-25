import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getAdminAgoraUsage } from "../controllers/agoraUsage.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/agora-usage:
 *   get:
 *     summary: Estimated Agora call minutes used this month
 *     description: >
 *       An estimate worked out from our own call logs, not read from Agora. Each call counts its minutes rounded up,
 *       times 2 people, because Agora bills every person in a channel. Counting starts at AGORA_USAGE_START (the first
 *       call on the current Agora account) or the 1st of the month, whichever is later. The answer is reused for 5 minutes.
 *     tags: [Admin Agora]
 *     responses:
 *       200:
 *         description: Estimated minutes used against the free monthly limit
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 estimated: { type: boolean, example: true }
 *                 usedMinutes: { type: integer, example: 368 }
 *                 limitMinutes: { type: integer, example: 10000 }
 *                 percentUsed: { type: number, example: 3.7 }
 *                 since: { type: string, format: date-time }
 *                 calls: { type: integer }
 *                 realMinutes: { type: integer }
 *                 recordedMinutes: { type: integer }
 *                 shortCalls: { type: integer, description: Calls of 5 seconds or less. Each still costs a full minute per person. }
 *                 updatedAt: { type: string, format: date-time }
 */
router.get("/agora-usage", asyncHandler(getAdminAgoraUsage));

export default router;
