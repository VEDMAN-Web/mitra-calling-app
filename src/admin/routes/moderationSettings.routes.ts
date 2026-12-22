import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getAdminModerationSettings, updateAdminModerationSettings } from "../controllers/moderationSettings.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/moderation-settings:
 *   get:
 *     summary: Get the 18+ upload check settings
 *     description: >
 *       Every image/video uploaded in the user and partner apps is checked for 18+ content. The model rates each image
 *       neutral / low / medium / high, and risk = chance of medium + high (0 to 1). An upload is rejected when its risk is at or above the limit.
 *       Returns what the server uses now (`settings`), what it would use if nothing was set by admin (`defaults`),
 *       and which fields admin has set (`custom`).
 *     tags: [Admin Moderation]
 *     responses:
 *       200:
 *         description: Current settings
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 settings: { $ref: '#/components/schemas/ModerationSettings' }
 *                 defaults: { $ref: '#/components/schemas/ModerationSettings' }
 *                 custom: { $ref: '#/components/schemas/ModerationSettings' }
 *                 updatedAt: { type: string, format: date-time, nullable: true }
 *   put:
 *     summary: Update the 18+ upload check settings
 *     description: >
 *       Send only the fields to change. `threshold` (images) and `videoThreshold` (videos) are numbers above 0 and up to 1:
 *       lower means stricter (0.6 rejects more), higher means more lenient (0.9 rejects only clear cases). A video is rejected when any
 *       checked frames (2 by default, or one 97%+ frame) reach `videoThreshold`; if only `threshold` is set, videos use it too. `enabled=false` switches the check off.
 *       `scanAdmin=true` also checks uploads made from the admin panel. Send `null` for a field to clear it (back to the default).
 *       Takes effect immediately on the server that saved it and within 30 seconds on other server instances. No restart needed.
 *     tags: [Admin Moderation]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               enabled: { type: boolean, nullable: true, example: true }
 *               threshold: { type: number, nullable: true, minimum: 0.01, maximum: 1, example: 0.8 }
 *               videoThreshold: { type: number, nullable: true, minimum: 0.01, maximum: 1, example: 0.8 }
 *               scanAdmin: { type: boolean, nullable: true, example: false }
 *     responses:
 *       200:
 *         description: Updated settings (same shape as GET)
 *       400:
 *         description: Unknown key, empty body, or a value out of range
 */
router.get("/moderation-settings", asyncHandler(getAdminModerationSettings));
router.put("/moderation-settings", asyncHandler(updateAdminModerationSettings));

export default router;
