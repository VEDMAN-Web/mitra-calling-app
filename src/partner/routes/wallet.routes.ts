import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  getWallet,
  getWalletTransactions,
  getPayoutAccount,
  putPayoutAccount,
  postWithdrawal,
  listWithdrawals,
} from "../controllers/wallet.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/wallet:
 *   get:
 *     summary: Wallet summary (available, pending, earned today)
 *     description: All amounts are in paise (₹1 = 100 paise). canWithdraw is false when payout details aren't approved, a request is already waiting, or the available balance is below the minimum — whyNot explains which.
 *     tags: [Partner Wallet]
 *     responses:
 *       200:
 *         description: Wallet summary
 */
router.get("/wallet", asyncHandler(getWallet));

/**
 * @openapi
 * /partners/wallet/transactions:
 *   get:
 *     summary: Ledger history (every rupee in and out), newest first
 *     tags: [Partner Wallet]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *     responses:
 *       200:
 *         description: Page of ledger lines
 */
router.get("/wallet/transactions", asyncHandler(getWalletTransactions));

/**
 * @openapi
 * /partners/payout-account:
 *   get:
 *     summary: My saved payout details (masked) and their approval status
 *     tags: [Partner Wallet]
 *     responses:
 *       200:
 *         description: Masked payout account, or account null if never saved
 *   put:
 *     summary: Save or change my payout details
 *     description: Any change sends status back to pending for admin review. method upi requires upiId; method bank requires accountHolder, accountNumber and ifsc. pan is optional.
 *     tags: [Partner Wallet]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [method]
 *             properties:
 *               method: { type: string, enum: [upi, bank] }
 *               upiId: { type: string }
 *               accountHolder: { type: string }
 *               accountNumber: { type: string }
 *               ifsc: { type: string }
 *               pan: { type: string }
 *     responses:
 *       200:
 *         description: Saved payout account (masked)
 *       400:
 *         description: Missing a required field for the chosen method
 */
router.get("/payout-account", asyncHandler(getPayoutAccount));
router.put("/payout-account", asyncHandler(putPayoutAccount));

/**
 * @openapi
 * /partners/withdrawals:
 *   post:
 *     summary: Ask to withdraw money
 *     description: Fails if payout details aren't approved, a request is already waiting, or the amount is below the minimum or above the available balance.
 *     tags: [Partner Wallet]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [amountPaise]
 *             properties:
 *               amountPaise: { type: integer, description: "Whole paise, ₹1 = 100 paise" }
 *     responses:
 *       201:
 *         description: The new withdrawal request
 *       400:
 *         description: Payout details not approved, or amount below minimum / above available balance
 *       409:
 *         description: A request is already waiting
 *   get:
 *     summary: My past withdrawal requests
 *     tags: [Partner Wallet]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *     responses:
 *       200:
 *         description: Page of withdrawal requests
 */
router.post("/withdrawals", asyncHandler(postWithdrawal));
router.get("/withdrawals", asyncHandler(listWithdrawals));

export default router;
