import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getDashboard } from "../controllers/dashboard.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/dashboard:
 *   get:
 *     summary: Admin home dashboard numbers
 *     description: >
 *       One call with everything the admin Home screen shows. "Today" means India time (IST), from 00:00 IST until now.
 *       Money is in paise (₹1 = 100 paise). users.usingNow is the number of users with an open app connection right now.
 *       partners.* and calls.* count only real (approved, self-registered) partners. jobs.incompleteProfiles counts approved
 *       partners that are missing a profile photo, preview clip, gallery image or video.
 *     tags: [Admin Dashboard]
 *     responses:
 *       200:
 *         description: Dashboard numbers
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 generatedAt: { type: string, format: date-time }
 *                 todayStartedAt: { type: string, format: date-time, description: "Start of today in India time." }
 *                 money:
 *                   type: object
 *                   properties:
 *                     todayPaise: { type: integer }
 *                     todayPayments: { type: integer }
 *                     yesterdayPaise: { type: integer }
 *                     differenceFromYesterdayPaise: { type: integer, description: "Can be negative." }
 *                 users:
 *                   type: object
 *                   properties:
 *                     usingNow: { type: integer }
 *                     newToday: { type: integer }
 *                     total: { type: integer }
 *                 partners:
 *                   type: object
 *                   properties:
 *                     realOnline: { type: integer }
 *                     realTotal: { type: integer }
 *                 calls:
 *                   type: object
 *                   properties:
 *                     realToday: { type: integer, description: "Answered calls today with real partners." }
 *                 jobs:
 *                   type: object
 *                   properties:
 *                     pendingApprovals: { type: integer }
 *                     openReports: { type: integer }
 *                     incompleteProfiles: { type: integer }
 */
router.get("/dashboard", asyncHandler(getDashboard));

export default router;
