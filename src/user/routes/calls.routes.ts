import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listCallHistory } from "../../shared/controllers/calls.controller";
import { checkCallEligibility, deductCallDiamonds, getAgoraToken, stopAgoraPublisher } from "../controllers/calls.controller";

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
 *     description: Call this right before starting a call (call:start over Socket.io) to decide what to show the user - e.g. warn "not enough diamonds" instead of letting the call ring and fail. Checks whether the user's diamond balance covers at least 1 minute at the per-minute call rate.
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
 *                 hasEnoughDiamonds: { type: boolean, description: "Whether the user's diamond balance covers at least 1 minute at the per-minute call rate." }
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
 *     summary: (Disabled) No longer deducts diamonds
 *     description: Diamonds are now deducted automatically on the backend, once per minute, as soon as both the user and the partner have joined the Agora call - there is nothing to call over REST for this anymore. This endpoint is a no-op kept only so older app builds that still call it don't error or get double-charged; it always deducts 0 and returns the current balance.
 *     tags: [Calls]
 *     responses:
 *       200:
 *         description: No-op - returns the current balance unchanged
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 diamondsCharged: { type: integer, description: "Always 0 - this endpoint is disabled." }
 *                 diamondBalance: { type: integer, description: "User's current diamond balance, unchanged." }
 *       404:
 *         description: User not found
 */
router.post("/deduct", requireUserAuth, asyncHandler(deductCallDiamonds));

/**
 * @openapi
 * /calls/agora-token:
 *   post:
 *     summary: Get an Agora RTC token for a background connection
 *     description: Generates an Agora channel name and RTC token for the caller to establish a background Agora connection while playing fake/fallback videos. Does NOT ring the partner, create a call record, deduct diamonds, or trigger any billing.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [partnerId]
 *             properties:
 *               partnerId: { type: string, description: "MongoDB ObjectId of the partner the user intends to connect with." }
 *     responses:
 *       200:
 *         description: Agora token and channel details
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 channel: { type: string, description: "Generated Agora channel name." }
 *                 token: { type: string, description: "Agora RTC token valid for 1 hour." }
 *                 uid: { type: integer, description: "Numeric UID derived from the authenticated user's ID." }
 *       400:
 *         description: Valid partnerId is required
 *       404:
 *         description: Partner not found
 */
router.post("/agora-token", requireUserAuth, asyncHandler(getAgoraToken));

/**
 * @openapi
 * /calls/agora-publisher/stop:
 *   post:
 *     summary: Stop the background Agora publisher for a channel
 *     description: Stops the cloud player that was started by agora-token. Call this when the user closes the fallback video call screen.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [channel]
 *             properties:
 *               channel: { type: string, description: "The channel name returned by agora-token." }
 *     responses:
 *       200:
 *         description: Publisher stopped
 */
router.post("/agora-publisher/stop", requireUserAuth, asyncHandler(stopAgoraPublisher));

export default router;
