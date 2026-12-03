import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listWithdrawalRequests, markPaid, reject } from "../controllers/withdrawals.controller";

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
 *         schema: { type: string, enum: [requested, paid, rejected] }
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

export default router;
