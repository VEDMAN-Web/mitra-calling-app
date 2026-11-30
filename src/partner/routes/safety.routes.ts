import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { blockUser, unblockUser, listBlocks, createReport } from "../controllers/safety.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/blocks:
 *   get:
 *     summary: Users I have blocked
 *     description: Returns each blocked user with id, name, avatarUrl (absolute URL) and blockedAt.
 *     tags: [Partner Safety]
 *     responses:
 *       200:
 *         description: List of blocked users
 */
router.get("/blocks", asyncHandler(listBlocks));

/**
 * @openapi
 * /partners/blocks/{userId}:
 *   post:
 *     summary: Block a user (idempotent)
 *     description: A blocked user cannot call, message, say hello or send gifts to this partner, and her chat list hides them. The blocked user is not told about the block.
 *     tags: [Partner Safety]
 *     parameters:
 *       - in: path
 *         name: userId
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Blocked
 *       400:
 *         description: Invalid user id
 *       404:
 *         description: User not found
 *   delete:
 *     summary: Unblock a user
 *     tags: [Partner Safety]
 *     parameters:
 *       - in: path
 *         name: userId
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Unblocked
 *       400:
 *         description: Invalid user id
 */
router.post("/blocks/:userId", asyncHandler(blockUser));
router.delete("/blocks/:userId", asyncHandler(unblockUser));

/**
 * @openapi
 * /partners/reports:
 *   post:
 *     summary: Report a user (Help and safety)
 *     tags: [Partner Safety]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [userId, reason]
 *             properties:
 *               userId: { type: string }
 *               reason: { type: string, enum: [abusive, sexual_harassment, spam, fake_profile, other] }
 *               note: { type: string, maxLength: 500 }
 *     responses:
 *       201:
 *         description: Report created (status open)
 *       400:
 *         description: Invalid user id, reason or note
 *       404:
 *         description: User not found
 */
router.post("/reports", asyncHandler(createReport));

export default router;
