import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  getAdminCallEmojis,
  postAdminCallEmoji,
  putAdminCallEmoji,
  removeAdminCallEmoji,
} from "../controllers/callEmojis.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/call-emojis:
 *   get:
 *     summary: List all configured video call emojis
 *     tags: [Admin Call Emojis]
 *     responses:
 *       200:
 *         description: List of call emojis
 *   post:
 *     summary: Add a new free video call emoji
 *     tags: [Admin Call Emojis]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [emoji, label]
 *             properties:
 *               emoji: { type: string, example: "🥳" }
 *               label: { type: string, example: "Party" }
 *               isActive: { type: boolean, default: true }
 *               sortOrder: { type: number, default: 0 }
 *     responses:
 *       201:
 *         description: Emoji created
 */
router.get("/call-emojis", asyncHandler(getAdminCallEmojis));
router.post("/call-emojis", asyncHandler(postAdminCallEmoji));

/**
 * @openapi
 * /admin/call-emojis/{id}:
 *   put:
 *     summary: Update a video call emoji
 *     tags: [Admin Call Emojis]
 *   delete:
 *     summary: Delete a video call emoji
 *     tags: [Admin Call Emojis]
 */
router.put("/call-emojis/:id", asyncHandler(putAdminCallEmoji));
router.delete("/call-emojis/:id", asyncHandler(removeAdminCallEmoji));

export default router;
