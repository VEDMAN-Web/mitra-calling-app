import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getRazorpayOverview, listRazorpayPayments } from "../controllers/razorpay.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/razorpay/overview:
 *   get:
 *     summary: Razorpay overview for the admin dashboard
 *     description: >
 *       Everything the admin Razorpay section shows, in one call. Money is in paise (₹1 = 100 paise). "Today" is India time.
 *       Every part (payments, settlements, payouts, razorpayX) has its own ok flag, so one Razorpay failure shows as an
 *       error card and does not break the rest. If no Razorpay key is set the call still returns 200 with
 *       configured false. mode is test or live, taken from the key prefix. Razorpay results are cached for 1 minute.
 *       payments.today counts the latest 500 payments at most (truncated tells when that limit was hit). Settlements are
 *       usually empty in test mode. razorpayX.configured is false until RAZORPAYX_ACCOUNT_NUMBER is set.
 *     tags: [Admin Razorpay]
 *     responses:
 *       200:
 *         description: Overview of payments, settlements, partner payouts and RazorpayX balance
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 configured: { type: boolean }
 *                 mode: { type: string, enum: [test, live], nullable: true }
 *                 generatedAt: { type: string, format: date-time }
 *                 payments:
 *                   type: object
 *                   properties:
 *                     ok: { type: boolean }
 *                     error: { type: string }
 *                     today:
 *                       type: object
 *                       properties:
 *                         paid: { type: object, properties: { count: { type: integer }, amountPaise: { type: integer } } }
 *                         failed: { type: object, properties: { count: { type: integer }, amountPaise: { type: integer } } }
 *                         refunded: { type: object, properties: { count: { type: integer }, amountPaise: { type: integer } } }
 *                         feesPaise: { type: integer }
 *                         truncated: { type: boolean }
 *                     recent: { type: array, items: { type: object }, description: "Latest 20 payments." }
 *                     recentFailed: { type: array, items: { type: object }, description: "Latest failed payments, with the reason." }
 *                 settlements:
 *                   type: object
 *                   properties:
 *                     ok: { type: boolean }
 *                     error: { type: string }
 *                     items: { type: array, items: { type: object } }
 *                 payouts:
 *                   type: object
 *                   description: Partner withdrawals from our own database (works without RazorpayX).
 *                   properties:
 *                     ok: { type: boolean }
 *                     counts: { type: object, description: "requested, processing, paid, rejected: each with count and amountPaise." }
 *                     recent: { type: array, items: { type: object } }
 *                 razorpayX:
 *                   type: object
 *                   properties:
 *                     configured: { type: boolean }
 *                     ok: { type: boolean }
 *                     balancePaise: { type: integer }
 *                     error: { type: string }
 */
router.get("/razorpay/overview", asyncHandler(getRazorpayOverview));

/**
 * @openapi
 * /admin/razorpay/payments:
 *   get:
 *     summary: List Razorpay payments
 *     description: >
 *       Payments from Razorpay, newest first, each matched to the app user and the diamonds bought when the order is ours.
 *       Razorpay cannot filter by status, so the status filter is applied to the page that was fetched: a filtered page
 *       can hold fewer than limit items while hasMore is still true. Returns 200 with configured false when no key is set.
 *     tags: [Admin Razorpay]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 25 }
 *         description: Capped at 100.
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [created, authorized, captured, refunded, failed] }
 *       - in: query
 *         name: from
 *         schema: { type: string, format: date-time }
 *         description: Only payments created at or after this time.
 *       - in: query
 *         name: to
 *         schema: { type: string, format: date-time }
 *         description: Only payments created before this time.
 *     responses:
 *       200:
 *         description: Page of payments
 *       400:
 *         description: Invalid status, from or to
 */
router.get("/razorpay/payments", asyncHandler(listRazorpayPayments));

export default router;
