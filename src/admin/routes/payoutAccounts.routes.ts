import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  getPayoutAccount,
  revealPayoutAccountDetails,
  approve,
  reject,
  postAdjustment,
} from "../controllers/payoutAccounts.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/partners/{id}/payout-account:
 *   get:
 *     summary: A partner's payout details (masked), next to her approved ID card
 *     description: Shows the partner's saved bank/UPI details with the account number and PAN masked, so an admin can review them for approval without exposing the full sensitive values.
 *     tags: [Admin Payout Accounts]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Masked payout account, or account null if she hasn't saved one
 *       400:
 *         description: Invalid partner id
 */
router.get("/partners/:id/payout-account", asyncHandler(getPayoutAccount));

/**
 * @openapi
 * /admin/partners/{id}/payout-account/reveal:
 *   post:
 *     summary: Show the full account number and PAN
 *     description: Decrypts and returns the partner's full account number and PAN, needed to verify her bank details before approving a payout account. This press is saved in the activity log.
 *     tags: [Admin Payout Accounts]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Full (decrypted) payout details
 *       404:
 *         description: Payout account not found
 */
router.post("/partners/:id/payout-account/reveal", asyncHandler(revealPayoutAccountDetails));

/**
 * @openapi
 * /admin/partners/{id}/payout-account/approve:
 *   post:
 *     summary: Approve a partner's payout details
 *     description: She cannot withdraw until this is approved. Notifies the partner.
 *     tags: [Admin Payout Accounts]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     responses:
 *       200:
 *         description: Approved
 *       404:
 *         description: Payout account not found
 */
router.post("/partners/:id/payout-account/approve", asyncHandler(approve));

/**
 * @openapi
 * /admin/partners/{id}/payout-account/reject:
 *   post:
 *     summary: Reject a partner's payout details, with a reason
 *     description: Used when the submitted bank/UPI details look wrong or suspicious (e.g. name mismatch). Notifies the partner with the reason so she can fix and resubmit.
 *     tags: [Admin Payout Accounts]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [reason]
 *             properties:
 *               reason: { type: string, description: "Why the payout details were rejected; shown back to the partner." }
 *     responses:
 *       200:
 *         description: Rejected
 *       400:
 *         description: reason is required
 *       404:
 *         description: Payout account not found
 */
router.post("/partners/:id/payout-account/reject", asyncHandler(reject));

/**
 * @openapi
 * /admin/partners/{id}/adjustment:
 *   post:
 *     summary: Correct a mistake in a partner's wallet balance
 *     description: Writes a signed adjustment ledger line with a written reason. Nothing in the ledger is ever edited or deleted.
 *     tags: [Admin Payout Accounts]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner whose wallet is being adjusted.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [amountPaise, reason]
 *             properties:
 *               amountPaise: { type: integer, description: "Whole paise, positive or negative" }
 *               reason: { type: string, description: "Why this adjustment is being made; kept as a permanent audit note on the ledger line." }
 *     responses:
 *       201:
 *         description: Adjustment recorded
 *       400:
 *         description: amountPaise or reason missing/invalid
 */
router.post("/partners/:id/adjustment", asyncHandler(postAdjustment));

export default router;
