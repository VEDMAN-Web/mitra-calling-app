import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listCallHistory } from "../../shared/controllers/calls.controller";
import { checkCallEligibility, deductCallDiamonds } from "../controllers/calls.controller";

const router = Router();

/**
 * @openapi
 * /calls/history:
 *   get:
 *     summary: List my call history (as a caller)
 *     description: Returns a paginated history of calls the authenticated user has made, for the call history/log screen. Calls themselves are started, accepted/declined and ended over Socket.io (call:start, call:respond, call:end) - there is no REST endpoint to start or end a call.
 *     tags: [Calls]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return (1-based)
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Max calls per page
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [pending, ongoing, declined, completed, missed] }
 *         description: Filter to only calls with this status
 *     responses:
 *       200:
 *         description: Page of past calls
 *       400:
 *         description: Invalid status value
 */
router.get("/history", requireUserAuth, asyncHandler(listCallHistory));

/**
 * @openapi
 * /calls/check-eligibility:
 *   post:
 *     summary: Check if I can start a call with this partner
 *     description: Call this right before starting a call (call:start over Socket.io) to decide what to show the user - e.g. warn "not enough diamonds" instead of letting the call ring and fail. Checks whether the partner is VIP (which affects the per-minute rate) and whether the user's diamond balance covers at least 1 minute at that rate.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [partnerId]
 *             properties:
 *               partnerId: { type: string, description: "MongoDB ObjectId of the partner the user wants to call." }
 *     responses:
 *       200:
 *         description: Eligibility check result
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 isVip: { type: boolean, description: "Whether this partner is VIP." }
 *                 hasEnoughDiamonds: { type: boolean, description: "Whether the user's diamond balance covers at least 1 minute at this partner's rate." }
 *       400:
 *         description: Valid partnerId is required
 *       404:
 *         description: Partner not found, or user not found
 */
router.post("/check-eligibility", requireUserAuth, asyncHandler(checkCallEligibility));

/**
 * @openapi
 * /calls/deduct:
 *   post:
 *     summary: Deduct diamonds for a chunk of call time
 *     description: Call this periodically while a call is ongoing (e.g. every 30s or every 1 min) to bill the user for that chunk. Looks up whether the partner is VIP to pick the right per-minute rate, then charges a proportional amount for the given duration - e.g. at a 50/min VIP rate, 30 seconds costs 25 diamonds and 60 seconds costs 50. The charge is capped at the user's remaining balance, never going negative.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [partnerId, durationSeconds]
 *             properties:
 *               partnerId: { type: string, description: "MongoDB ObjectId of the partner being called." }
 *               durationSeconds: { type: number, example: 30, description: "Length of the call chunk to bill for, in seconds (typically 30 or 60)." }
 *     responses:
 *       200:
 *         description: Diamonds deducted
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 diamondsCharged: { type: integer, description: "How many diamonds were actually deducted for this chunk." }
 *                 diamondBalance: { type: integer, description: "User's diamond balance after this deduction." }
 *       400:
 *         description: Valid partnerId is required, or durationSeconds must be a positive number
 *       404:
 *         description: Partner not found, or user not found
 */
router.post("/deduct", requireUserAuth, asyncHandler(deductCallDiamonds));

export default router;
