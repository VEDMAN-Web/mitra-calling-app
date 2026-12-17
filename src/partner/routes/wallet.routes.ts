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
 *     description: All amounts are in paise (₹1 = 100 paise). canWithdraw is false when payout details are missing or rejected, a request is already waiting, or the available balance is below the minimum — whyNot explains which.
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
 *     description: Returns every wallet ledger line - earnings such as fixed pay, gift bonus and call pay, plus withdrawals, reversals and admin adjustments - for the Partner Wallet screen's transaction list.
 *     tags: [Partner Wallet]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of ledger lines per page.
 *     responses:
 *       200:
 *         description: Page of ledger lines
 */
router.get("/wallet/transactions", asyncHandler(getWalletTransactions));

/**
 * @openapi
 * /partners/payout-account:
 *   get:
 *     summary: My saved payout details (masked) and their status
 *     description: Used by the Payout details screen to show what's on file (masked). Saved details can be used at once; admin checks them on each withdrawal request.
 *     tags: [Partner Wallet]
 *     responses:
 *       200:
 *         description: Masked payout account, or account null if never saved
 *   put:
 *     summary: Save or change my payout details
 *     description: Saved details can be used at once; admin checks them on each withdrawal request. method upi requires upiId; method bank requires accountHolder, accountNumber and ifsc. pan is optional.
 *     tags: [Partner Wallet]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [method]
 *             properties:
 *               method: { type: string, enum: [upi, bank], description: "Payout method; determines which other fields are required." }
 *               upiId: { type: string, description: "UPI id to pay out to; required when method is upi." }
 *               accountHolder: { type: string, description: "Bank account holder name; required when method is bank." }
 *               accountNumber: { type: string, description: "Bank account number; required when method is bank." }
 *               ifsc: { type: string, description: "Bank IFSC code; required when method is bank." }
 *               pan: { type: string, description: "PAN number; optional for either method." }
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
 *     description: Fails if payout details are missing or rejected, a request is already waiting, or the amount is below the minimum or above the available balance.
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
 *         description: Payout details missing or rejected, or amount below minimum / above available balance
 *       409:
 *         description: A request is already waiting
 *   get:
 *     summary: My past withdrawal requests
 *     description: Returns this partner's withdrawal history, each with its status (requested, processing, paid, rejected), payoutMode (manual, razorpayx), payout destination and admin rejection reason when applicable.
 *     tags: [Partner Wallet]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of withdrawal requests per page.
 *     responses:
 *       200:
 *         description: Page of withdrawal requests
 */
router.post("/withdrawals", asyncHandler(postWithdrawal));
router.get("/withdrawals", asyncHandler(listWithdrawals));

export default router;
