import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getDashboard, getPayoutSummary, listGiftHistory, getGiftSummary } from "../controllers/earnings.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/dashboard:
 *   get:
 *     summary: Today's home screen summary (fixed pay, gift bonus, KPIs)
 *     description: Returns today's dashboard numbers, computed on the fly from today's attendance, calls, and gift bonus records. All money is in rupees (INR), including giftBonusToday and totalPayoutToday = fixedPayToday + giftBonusToday.
 *     tags: [Partner Profile]
 *     responses:
 *       200:
 *         description: Today's dashboard numbers
 */
router.get("/dashboard", asyncHandler(getDashboard));

/**
 * @openapi
 * /partners/payout:
 *   get:
 *     summary: Daily payout summary (fixed pay + gift bonus for one day) plus current wallet balance
 *     description: Returns the fixed pay plus gift bonus total for the given date (defaults to today). fixedPay, giftBonus and totalPayout are in rupees (INR). availablePaise and pendingPaise are the partner's current wallet balance (whole paise) — see /partners/wallet for the full breakdown and withdrawals.
 *     tags: [Partner Profile]
 *     parameters:
 *       - in: query
 *         name: date
 *         schema: { type: string, format: date }
 *         description: Defaults to today (YYYY-MM-DD)
 *     responses:
 *       200:
 *         description: Payout summary for the given date
 */
router.get("/payout", asyncHandler(getPayoutSummary));

/**
 * @openapi
 * /partners/gifts/summary:
 *   get:
 *     summary: Gift totals for one day (count, gift value, bonus, share)
 *     description: Returns how many gifts the partner received on the given date (IST), the total gift value in diamonds (giftDiamondsTotal), and the bonus in rupees (bonusTotalInr).
 *     tags: [Partner Profile]
 *     parameters:
 *       - in: query
 *         name: date
 *         schema: { type: string, format: date }
 *         description: Defaults to today in India time (YYYY-MM-DD)
 *     responses:
 *       200:
 *         description: Gift totals for the day
 *       400:
 *         description: date must be YYYY-MM-DD
 */
router.get("/gifts/summary", asyncHandler(getGiftSummary));

/**
 * @openapi
 * /partners/gifts:
 *   get:
 *     summary: List my gift bonus history
 *     description: Returns a paginated history of gifts the partner received. Each item has id, giftId, label, emoji, valueDiamonds (gift value in diamonds), bonusInr (her bonus in rupees), from (id, name) and createdAt. The page and limit query params are unchanged.
 *     tags: [Partner Profile]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of gift history items per page.
 *     responses:
 *       200:
 *         description: Page of gift history items
 */
router.get("/gifts", asyncHandler(listGiftHistory));

export default router;
