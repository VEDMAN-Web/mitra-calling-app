import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getRates, updateRates } from "../controllers/callRates.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/call-rates:
 *   get:
 *     summary: Get the current per-minute call diamond rate
 *     description: Returns how many diamonds a video call costs per minute. Falls back to the built-in default rate until an admin sets one.
 *     tags: [Admin Call Rates]
 *     responses:
 *       200:
 *         description: Current call rate
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 callRates:
 *                   type: object
 *                   properties:
 *                     ratePerMinute: { type: number, description: "Diamonds charged per minute of a call." }
 *                     partnerInrPerCallDiamond: { type: number, description: "INR paid to partner per call diamond deducted." }
 *                     partnerInrPerGiftDiamond: { type: number, description: "INR paid to partner per gift diamond spent." }
 *                     realPartnerUnarchiveHours: { type: number, description: "Deprecated/unused: partner archiving is disabled; videos loop for both real and non-real partners." }
 *                     chatImageMaxMb: { type: number, description: "Maximum chat image upload size in MB for both user and partner apps (default 3)." }
 */
router.get("/call-rates", asyncHandler(getRates));

/**
 * @openapi
 * /admin/call-rates:
 *   put:
 *     summary: Update call and partner diamond-to-rupee rates
 *     description: Updates per-minute call diamond cost and/or partner INR per call/gift diamond. Takes effect immediately on the next call chunk or gift.
 *     tags: [Admin Call Rates]
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               ratePerMinute: { type: number, description: "New diamonds-per-minute rate for calls." }
 *               partnerInrPerCallDiamond: { type: number, description: "New INR paid to partner per call diamond." }
 *               partnerInrPerGiftDiamond: { type: number, description: "New INR paid to partner per gift diamond." }
 *               realPartnerUnarchiveHours: { type: number, description: "Deprecated/unused: partner archiving is disabled; videos loop for both real and non-real partners." }
 *               chatImageMaxMb: { type: number, description: "Max chat image upload size in MB (default 3, max 50)." }
 *     responses:
 *       200:
 *         description: Updated call rate
 *       400:
 *         description: ratePerMinute is required, or isn't a non-negative number
 */
router.put("/call-rates", asyncHandler(updateRates));

export default router;
