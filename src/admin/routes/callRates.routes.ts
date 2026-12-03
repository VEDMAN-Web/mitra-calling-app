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
 *     summary: Get the current per-minute call diamond rates
 *     description: Returns how many diamonds a video call costs per minute, separately for VIP and non-VIP partners. Falls back to the built-in default rate until an admin sets one.
 *     tags: [Admin Call Rates]
 *     responses:
 *       200:
 *         description: Current call rates
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 callRates:
 *                   type: object
 *                   properties:
 *                     vipRatePerMinute: { type: number, description: "Diamonds charged per minute when calling a VIP partner." }
 *                     normalRatePerMinute: { type: number, description: "Diamonds charged per minute when calling a non-VIP partner." }
 */
router.get("/call-rates", asyncHandler(getRates));

/**
 * @openapi
 * /admin/call-rates:
 *   put:
 *     summary: Set the per-minute call diamond rates
 *     description: Updates how many diamonds a video call costs per minute. Send either field, or both; an omitted field keeps its current value. Takes effect on the next call started or billed, no restart needed.
 *     tags: [Admin Call Rates]
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               vipRatePerMinute: { type: number, description: "New diamonds-per-minute rate for calls to VIP partners." }
 *               normalRatePerMinute: { type: number, description: "New diamonds-per-minute rate for calls to non-VIP partners." }
 *     responses:
 *       200:
 *         description: Updated call rates
 *       400:
 *         description: Neither field was given, or a given value isn't a non-negative number
 */
router.put("/call-rates", asyncHandler(updateRates));

export default router;
