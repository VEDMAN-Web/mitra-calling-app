import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listBuyers } from "../controllers/buyers.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/buyers:
 *   get:
 *     summary: Everyone who paid for diamonds
 *     description: >
 *       One row for each person, the latest payment first, with all their payments (Razorpay and Google Play), and the
 *       totals. Money is in rupees. "Today" and "this month" are India time. At most 2000 people are listed; the totals
 *       count everyone. Payments that are not in our live Razorpay account, and Google Play tests, are marked test and are not counted.
 *     tags: [Admin Buyers]
 *     responses:
 *       200:
 *         description: Totals and buyers
 *       502:
 *         description: Razorpay did not answer, so it is not known which payments reached our account
 */
router.get("/buyers", asyncHandler(listBuyers));

export default router;
