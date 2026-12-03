import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listNotifications, markNotificationsRead } from "../controllers/notifications.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/notifications:
 *   get:
 *     summary: My notifications (newest first) with the unread count
 *     description: Notifications for verification results, missed calls and gifts. The same record is pushed live as notification:new over Socket.io.
 *     tags: [Partner Notifications]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20, maximum: 50 }
 *         description: Number of notifications per page, capped at 50.
 *     responses:
 *       200:
 *         description: Page of notifications and the unread count
 */
router.get("/", asyncHandler(listNotifications));

/**
 * @openapi
 * /partners/notifications/read:
 *   post:
 *     summary: Mark notifications as read
 *     description: With no ids, marks all of my notifications as read. Returns the unread count after the change.
 *     tags: [Partner Notifications]
 *     requestBody:
 *       required: false
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               ids: { type: array, items: { type: string }, description: "Notification ids to mark as read; if omitted, every unread notification is marked read." }
 *     responses:
 *       200:
 *         description: Unread count after marking
 *       400:
 *         description: ids must be an array of notification ids
 */
router.post("/read", asyncHandler(markNotificationsRead));

export default router;
