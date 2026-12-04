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
 */
router.get("/call-rates", asyncHandler(getRates));

/**
 * @openapi
 * /admin/call-rates:
 *   put:
 *     summary: Set the per-minute call diamond rate
 *     description: Updates how many diamonds a video call costs per minute. Takes effect on the next call started or billed, no restart needed.
 *     tags: [Admin Call Rates]
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               ratePerMinute: { type: number, description: "New diamonds-per-minute rate for calls." }
 *     responses:
 *       200:
 *         description: Updated call rate
 *       400:
 *         description: ratePerMinute is required, or isn't a non-negative number
 */
router.put("/call-rates", asyncHandler(updateRates));

export default router;
