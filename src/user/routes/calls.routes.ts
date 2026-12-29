import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listCallHistory } from "../../shared/controllers/calls.controller";
import { listCallEmojis } from "../../shared/controllers/callEmoji.controller";
import { checkCallEligibility, deductCallDiamonds, getAgoraToken, logCallOutcome, stopAgoraPublisher } from "../controllers/calls.controller";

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
 *                 hasEnoughDiamonds: { type: boolean, description: "Whether the user's diamond balance covers at least 1 minute at the per-minute call rate, or the user has a free 30s first call available." }
 *                 freeCallAvailable: { type: boolean, description: "True if this user still has their one-time 30s free first call available." }
 *                 freeCallSeconds: { type: integer, description: "Free seconds available on the first connected call (30 when freeCallAvailable is true, otherwise 0)." }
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
 *     summary: Start a direct-video fallback call and get an Agora RTC token + videoUrl
 *     description: Creates an ongoing CallLog for the partner's next unwatched video (used for non-real partners or fallback when a real partner is offline, busy, or doesn't answer), marks that video watched, and returns the Agora channel/token details along with videoUrl for client-side playback (without Agora Media Pull). Join the Agora channel in Flutter and emit call:joined over Socket.io with callId to begin diamond billing.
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
 *               initiatedBy: { type: string, enum: [user, partner], default: user, description: "Who initiated the call (pass 'partner' when the user accepted a partner-side/incoming call)." }
 *     responses:
 *       200:
 *         description: Agora token, channel, videoUrl, and call details
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 callId: { type: string, description: "Created CallLog ID (pass to call:joined and call:end)." }
 *                 channel: { type: string, description: "Generated Agora channel name (equals callId)." }
 *                 token: { type: string, description: "Agora RTC token valid for 1 hour." }
 *                 uid: { type: integer, description: "Numeric UID derived from the authenticated user's ID." }
 *                 publisherUid: { type: integer, description: "Legacy UID retained for backwards compatibility (unused when isDirectVideo is true)." }
 *                 videoUrl: { type: string, description: "Absolute URL of the partner's next video for direct playback in the app (loops back to the first video after all have been watched)." }
 *                 isDirectVideo: { type: boolean, description: "True when the app should join Agora in the background and play videoUrl locally instead of waiting for a remote Agora stream." }
 *                 isFreeTrial: { type: boolean, description: "True if the user's 30s free first call applies when this call connects." }
 *                 freeCallSeconds: { type: integer, description: "30 when isFreeTrial is true, otherwise 0." }
 *                 allVideosWatched: { type: boolean, description: "Always false — partner profiles never archive and videos loop from the first entry." }
 *                 remainingVideos: { type: integer, description: "Number of videos left in the current cycle before looping back to the first video." }
 *       400:
 *         description: Valid partnerId is required
 *       402:
 *         description: Insufficient diamond balance
 *       403:
 *         description: Partner is not available
 *       404:
 *         description: Partner not found or has no videos
 *       409:
 *         description: You are already in a call
 */
router.post("/agora-token", requireUserAuth, asyncHandler(getAgoraToken));

/**
 * @openapi
 * /calls/agora-publisher/stop:
 *   post:
 *     summary: Stop an Agora Cloud Player video call
 *     description: Ends the ongoing call (stopping billing and updating CallLog) and stops the Agora Cloud Player. You can also end the call via Socket.io call:end.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               callId: { type: string, description: "The callId returned by agora-token." }
 *               channel: { type: string, description: "Alias for callId (optional if callId is provided)." }
 *     responses:
 *       200:
 *         description: Publisher stopped and call ended
 *       400:
 *         description: Valid callId is required
 *       403:
 *         description: Not a participant of this call
 *       404:
 *         description: Call not found
 */
router.post("/agora-publisher/stop", requireUserAuth, asyncHandler(stopAgoraPublisher));

/**
 * @openapi
 * /calls/outcome:
 *   post:
 *     summary: Record a declined or missed call in call history and chat
 *     description: Logs a call that ended before connecting (declined or missed) - used for client-simulated incoming/fallback calls so they show up in /calls/history, Admin /calls, and chat history.
 *     tags: [Calls]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [partnerId, status]
 *             properties:
 *               partnerId: { type: string, description: "MongoDB ObjectId of the partner." }
 *               status: { type: string, enum: [declined, missed], description: "Outcome of the unaccepted call." }
 *               initiatedBy: { type: string, enum: [user, partner], default: partner, description: "Who initiated the call." }
 *               callId: { type: string, description: "Optional existing pending callId if the ring was started via call:start." }
 *     responses:
 *       201:
 *         description: Call outcome recorded in CallLog and chat
 *       200:
 *         description: Outcome already finalized for this callId
 *       400:
 *         description: Invalid partnerId, status, initiatedBy, or callId
 *       404:
 *         description: Partner not found
 */
router.post("/outcome", requireUserAuth, asyncHandler(logCallOutcome));

/**
 * @openapi
 * /calls/emojis:
 *   get:
 *     summary: List active free emojis for live video calls
 *     description: Returns admin-configured free emojis available to send during a video call (0 diamonds).
 *     tags: [Calls]
 *     responses:
 *       200:
 *         description: Active call emojis
 */
router.get("/emojis", requireUserAuth, asyncHandler(listCallEmojis));

export default router;
