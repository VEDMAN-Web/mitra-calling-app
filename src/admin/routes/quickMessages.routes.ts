import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  getAdminQuickMessages,
  postAdminQuickMessage,
  putAdminQuickMessage,
  removeAdminQuickMessage,
} from "../controllers/quickMessages.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/quick-messages:
 *   get:
 *     summary: List all admin-configured messages
 *     tags: [Admin Quick Messages]
 *     responses:
 *       200:
 *         description: List of quick messages
 *   post:
 *     summary: Add a new message for the user app list
 *     tags: [Admin Quick Messages]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [text]
 *             properties:
 *               text: { type: string, example: "Hi, how are you?" }
 *               isActive: { type: boolean, default: true }
 *               sortOrder: { type: number, default: 0 }
 *     responses:
 *       201:
 *         description: Quick message created
 */
router.get("/quick-messages", asyncHandler(getAdminQuickMessages));
router.post("/quick-messages", asyncHandler(postAdminQuickMessage));

/**
 * @openapi
 * /admin/quick-messages/{id}:
 *   put:
 *     summary: Update an admin-configured message
 *     tags: [Admin Quick Messages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Quick message updated
 *   delete:
 *     summary: Delete an admin-configured message
 *     tags: [Admin Quick Messages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Quick message deleted
 */
router.put("/quick-messages/:id", asyncHandler(putAdminQuickMessage));
router.delete("/quick-messages/:id", asyncHandler(removeAdminQuickMessage));

export default router;
