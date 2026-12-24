import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  listWithdrawalRequests,
  markPaid,
  revealPayTo,
  payViaRazorpayX,
  reject,
  getAdminPayoutSettings,
  updateAdminPayoutSettings,
} from "../controllers/withdrawals.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/withdrawals:
 *   get:
 *     summary: List withdrawal requests (Money > Withdrawal requests)
 *     description: Lets an admin see which partners are waiting to be paid out, so money can be sent from the bank app and the request marked paid.
 *     tags: [Admin Withdrawals]
 *     parameters:
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [requested, processing, paid, rejected] }
 *         description: Omit to get every request
 *     responses:
 *       200:
 *         description: List of withdrawal requests
 */
router.get("/withdrawals", asyncHandler(listWithdrawalRequests));

/**
 * @openapi
 * /admin/withdrawals/{id}/mark-paid:
 *   post:
 *     summary: Mark a request as paid, after sending the money from the bank app
 *     description: Requires the bank reference number (UTR) as proof the money really left. Notifies the partner.
 *     tags: [Admin Withdrawals]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the withdrawal request.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [utr]
 *             properties:
 *               utr: { type: string, description: "Bank UTR/reference number proving the transfer was made." }
 *     responses:
 *       200:
 *         description: Request marked paid
 *       400:
 *         description: utr is required
 *       404:
 *         description: Withdrawal request not found
 *       409:
 *         description: This request has already been processed
 */
router.post("/withdrawals/:id/mark-paid", asyncHandler(markPaid));

/**
 * @openapi
 * /admin/withdrawals/{id}/reveal:
 *   post:
 *     summary: Show the full UPI / bank details saved with this request
 *     description: These are the details to pay, even if the partner has changed her payout account since. Logged to the activity log.
 *     tags: [Admin Withdrawals]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: method, upiId, accountHolder, accountNumber, ifsc, pan
 *       404:
 *         description: Withdrawal request not found
 */
router.post("/withdrawals/:id/reveal", asyncHandler(revealPayTo));

/**
 * @openapi
 * /admin/withdrawals/{id}/reject:
 *   post:
 *     summary: Reject a withdrawal request
 *     description: Writes the money back to her wallet (a withdrawal_reversal ledger line) and notifies the partner with the reason.
 *     tags: [Admin Withdrawals]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the withdrawal request.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [reason]
 *             properties:
 *               reason: { type: string, description: "e.g. wrong bank details, name does not match ID, suspicious earnings, other" }
 *     responses:
 *       200:
 *         description: Request rejected
 *       400:
 *         description: reason is required
 *       404:
 *         description: Withdrawal request not found
 *       409:
 *         description: This request has already been processed
 */
router.post("/withdrawals/:id/reject", asyncHandler(reject));

/**
 * @openapi
 * /admin/withdrawals/{id}/pay-razorpay:
 *   post:
 *     summary: Trigger automatic RazorpayX payout for a waiting withdrawal request
 *     description: Sends the payout via RazorpayX (UPI or Bank IMPS) for a withdrawal currently in 'requested' status. Moves status to 'processing' (or 'paid' immediately if RazorpayX completes synchronously); final confirmation and UTR arrive via webhook.
 *     tags: [Admin Withdrawals]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the withdrawal request.
 *     responses:
 *       200:
 *         description: Payout triggered via RazorpayX
 *       404:
 *         description: Withdrawal request not found
 *       409:
 *         description: This request has already been processed
 *       502:
 *         description: RazorpayX API error (request reverted to requested)
 *       503:
 *         description: RazorpayX is not configured on the server
 */
router.post("/withdrawals/:id/pay-razorpay", asyncHandler(payViaRazorpayX));

/**
 * @openapi
 * /admin/payout-settings:
 *   get:
 *     summary: Get partner withdrawal payout mode (Manual vs RazorpayX Auto)
 *     description: Returns the stored auto payout setting (not used any more) and whether RazorpayX credentials are configured on the server.
 *     tags: [Admin Withdrawals]
 *     responses:
 *       200:
 *         description: Current payout settings
 *   put:
 *     summary: Toggle partner withdrawal payout mode (Manual vs RazorpayX Auto)
 *     description: "Not used any more: every request waits for an admin, who pays by hand or with pay-razorpay. The setting is only stored. Enabling requires RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET, and RAZORPAYX_ACCOUNT_NUMBER to be set."
 *     tags: [Admin Withdrawals]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [autoPayoutEnabled]
 *             properties:
 *               autoPayoutEnabled: { type: boolean }
 *     responses:
 *       200:
 *         description: Updated payout settings
 *       400:
 *         description: Invalid body or RazorpayX is not configured
 */
router.get("/payout-settings", asyncHandler(getAdminPayoutSettings));
router.put("/payout-settings", asyncHandler(updateAdminPayoutSettings));

export default router;
