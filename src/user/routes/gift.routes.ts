import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { sendGift } from "../controllers/gift.controller";

const router = Router();
router.use(requireUserAuth);

/**
 * @openapi
 * /discover/{partnerId}/gift:
 *   post:
 *     summary: Send a gift to a partner (spends diamonds from the user's wallet)
 *     description: Deducts the gift's diamond cost from the sender's wallet and credits half of that amount to the partner's gift bonus ledger.
 *     tags: [Discover]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *         description: The partner to send the gift to
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [giftId]
 *             properties:
 *               giftId: { type: string, example: "rose", description: "Id of the gift to send; must match one of the configured gifts" }
 *     responses:
 *       201:
 *         description: Gift sent, sender's new diamond balance returned
 *       400:
 *         description: Invalid giftId
 *       402:
 *         description: Insufficient diamond balance
 *       403:
 *         description: Partner is not available (blocked)
 *       404:
 *         description: Partner not found
 */
router.post("/:partnerId/gift", asyncHandler(sendGift));

export default router;
