import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getBalance, listPackages, purchasePackage, listTransactions } from "../controllers/diamonds.controller";
import { createRazorpayOrder, verifyRazorpayPayment } from "../controllers/razorpay.controller";
import { verifyGooglePlayPurchase } from "../controllers/googlePlay.controller";

const router = Router();
router.use(requireUserAuth);

/**
 * @openapi
 * /diamonds/balance:
 *   get:
 *     summary: Get my diamond balance (wallet header)
 *     description: Returns the authenticated user's current diamond balance, as shown in the wallet header on every screen.
 *     tags: [Diamonds]
 *     responses:
 *       200:
 *         description: Current balance
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 diamondBalance: { type: number }
 */
router.get("/balance", asyncHandler(getBalance));

/**
 * @openapi
 * /diamonds/packages:
 *   get:
 *     summary: List diamond packages (Get more diamonds)
 *     description: Lists the purchasable diamond packages shown on the "Get more diamonds" screen.
 *     tags: [Diamonds]
 *     responses:
 *       200:
 *         description: Available diamond packages
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 packages:
 *                   type: array
 *                   items: { $ref: '#/components/schemas/DiamondPackage' }
 *                 googlePlayBilling: { type: boolean, description: "true: buy through Google's payment choice screen. false: go straight to Razorpay." }
 */
router.get("/packages", asyncHandler(listPackages));

/**
 * @openapi
 * /diamonds/purchase:
 *   post:
 *     summary: Purchase a diamond package (demo purchase only, no real payment)
 *     description: Credits the user's wallet with the diamonds from the given package and records a purchase transaction. No real payment is processed.
 *     tags: [Diamonds]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [packageId]
 *             properties:
 *               packageId: { type: string, description: "The package's _id, as returned by GET /diamonds/packages", example: "6b0fe86144dffbb6cc24e59b" }
 *     responses:
 *       201:
 *         description: Purchase applied, new balance returned
 *       400:
 *         description: Invalid packageId
 */
router.post("/purchase", asyncHandler(purchasePackage));

/**
 * @openapi
 * /diamonds/history:
 *   get:
 *     summary: Get full user diamond wallet history
 *     description: Returns the authenticated user's full diamond wallet history (purchases, gifts sent, call deductions, signup bonus) with partner profile details, gift/call/package details, and lifetime totals.
 *     tags: [Diamonds]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return (1-based)
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20, maximum: 100 }
 *         description: Max transactions per page
 *       - in: query
 *         name: type
 *         schema: { type: string, example: "purchase,gift_sent,call_deduction,signup_bonus" }
 *         description: Optional comma-separated filter (purchase, call_deduction, gift_sent, signup_bonus). Omit or pass 'all' for every type.
 *     responses:
 *       200:
 *         description: Full wallet history with summary and partner details
 *       400:
 *         description: Invalid type filter
 */
router.get("/history", asyncHandler(listTransactions));

/**
 * @openapi
 * /diamonds/transactions:
 *   get:
 *     summary: List my diamond transaction history
 *     description: Alias of GET /diamonds/history. Returns a paginated history of all user diamond transactions (purchases, call deductions, gifts sent, signup bonus) with partner profile details.
 *     tags: [Diamonds]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return (1-based)
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20, maximum: 100 }
 *         description: Max transactions per page
 *       - in: query
 *         name: type
 *         schema: { type: string }
 *         description: Optional comma-separated filter (purchase, call_deduction, gift_sent, signup_bonus)
 *     responses:
 *       200:
 *         description: Page of transactions with partner profile details
 */
router.get("/transactions", asyncHandler(listTransactions));

/**
 * @openapi
 * /diamonds/razorpay/order:
 *   post:
 *     summary: Start a real Razorpay purchase of a diamond package
 *     description: Creates a Razorpay order for the package. The price comes from the server's package, never from the app. Open Razorpay Checkout with the returned keyId, orderId, amount and currency, then call POST /diamonds/razorpay/verify with the checkout result.
 *     tags: [Diamonds]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [packageId]
 *             properties:
 *               packageId: { type: string, description: "The package's _id, as returned by GET /diamonds/packages" }
 *               playToken: { type: string, description: "externalTransactionToken from Google's payment choice screen, when the user picked Razorpay there" }
 *     responses:
 *       201:
 *         description: Order created
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 keyId: { type: string }
 *                 orderId: { type: string }
 *                 amount: { type: integer, description: "In paise" }
 *                 currency: { type: string, example: "INR" }
 *                 packageId: { type: string }
 *                 diamonds: { type: integer }
 *                 prefill: { type: object, properties: { email: { type: string }, name: { type: string } } }
 *       400:
 *         description: Invalid packageId
 *       503:
 *         description: Payments are not configured on the server
 */
router.post("/razorpay/order", asyncHandler(createRazorpayOrder));

/**
 * @openapi
 * /diamonds/razorpay/verify:
 *   post:
 *     summary: Confirm a Razorpay payment and add the diamonds
 *     description: Send the three values Razorpay Checkout returns on success. The server checks the signature and the payment with Razorpay, then adds the package's diamonds once. Calling it again for the same order is safe and just returns the balance.
 *     tags: [Diamonds]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [razorpayOrderId, razorpayPaymentId, razorpaySignature]
 *             properties:
 *               razorpayOrderId: { type: string }
 *               razorpayPaymentId: { type: string }
 *               razorpaySignature: { type: string }
 *     responses:
 *       200:
 *         description: Diamonds added (or already added), new balance returned
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 diamondBalance: { type: integer }
 *                 diamondsAdded: { type: integer }
 *                 message: { type: string }
 *       400:
 *         description: Signature or payment does not match
 *       402:
 *         description: Payment is not complete
 *       404:
 *         description: Order not found for this user
 */
router.post("/razorpay/verify", asyncHandler(verifyRazorpayPayment));

/**
 * @openapi
 * /diamonds/google/verify:
 *   post:
 *     summary: Confirm a Google Play purchase and add the diamonds
 *     description: Send the purchase token Google Play returned. The server checks the purchase with Google, adds the package's diamonds once, and marks the purchase as used. Calling it again for the same token is safe and just returns the balance.
 *     tags: [Diamonds]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [productId, purchaseToken]
 *             properties:
 *               productId: { type: string, description: "The Google Play product id, the same as the package's id", example: "starter" }
 *               purchaseToken: { type: string }
 *     responses:
 *       200:
 *         description: Diamonds added (or already added), new balance returned
 *       400:
 *         description: Google does not know this purchase, or it was cancelled
 *       402:
 *         description: Payment is not complete yet
 *       503:
 *         description: Google Play is not configured on the server
 */
router.post("/google/verify", asyncHandler(verifyGooglePlayPurchase));

export default router;
