import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { blockPartner, unblockPartner, listBlockedPartners, reportPartner } from "../controllers/safety.controller";

const router = Router();

/**
 * @openapi
 * /users/blocks/{partnerId}:
 *   post:
 *     summary: Block a partner (idempotent)
 *     description: A blocked partner cannot call or message, and is left out of the discover feed and reels. Chats, call history, wallet history, favorites and the profile still show the partner with `isBlocked: true`. The partner is not told about the block.
 *     tags: [User Safety]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the partner to block.
 *     responses:
 *       200:
 *         description: Blocked (also returned if the partner was already blocked)
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 partnerId: { type: string }
 *                 blocked: { type: boolean }
 *       400:
 *         description: Invalid partner id
 *       401:
 *         description: Missing or invalid Authorization header
 *       404:
 *         description: Partner not found
 */
router.post("/blocks/:partnerId", requireUserAuth, asyncHandler(blockPartner));

/**
 * @openapi
 * /users/blocks/{partnerId}:
 *   delete:
 *     summary: Unblock a partner (idempotent)
 *     description: Removes this user's block.
 *     tags: [User Safety]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Not blocked any more
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 partnerId: { type: string }
 *                 blocked: { type: boolean }
 *       400:
 *         description: Invalid partner id
 *       401:
 *         description: Missing or invalid Authorization header
 */
router.delete("/blocks/:partnerId", requireUserAuth, asyncHandler(unblockPartner));

/**
 * @openapi
 * /users/blocks:
 *   get:
 *     summary: List partners I have blocked (paginated, newest first)
 *     tags: [User Safety]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20, maximum: 50 }
 *     responses:
 *       200:
 *         description: A page of blocked partners
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 page: { type: integer }
 *                 limit: { type: integer }
 *                 total: { type: integer }
 *                 hasMore: { type: boolean }
 *                 blocks:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       partnerId: { type: string }
 *                       name: { type: string, nullable: true }
 *                       age: { type: integer, nullable: true }
 *                       avatarUrl: { type: string, nullable: true }
 *                       blockedAt: { type: string, format: date-time }
 *       401:
 *         description: Missing or invalid Authorization header
 */
router.get("/blocks", requireUserAuth, asyncHandler(listBlockedPartners));

/**
 * @openapi
 * /users/reports:
 *   post:
 *     summary: Report a partner (Help and safety)
 *     description: Files a safety report against a partner for admin review. Fails with 409 if the user already has an open (unresolved) report against this partner.
 *     tags: [User Safety]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [partnerId, reason]
 *             properties:
 *               partnerId: { type: string, description: "MongoDB ObjectId of the partner being reported." }
 *               reason: { type: string, enum: [underage, sexual_harassment, abusive, spam, fake_profile, other], description: "Category of the complaint." }
 *               note: { type: string, maxLength: 500, description: "Optional free-text details about the report." }
 *     responses:
 *       201:
 *         description: Report created (status open)
 *       400:
 *         description: Invalid partner id, reason or note
 *       401:
 *         description: Missing or invalid Authorization header
 *       404:
 *         description: Partner not found
 *       409:
 *         description: An open report by this user against this partner already exists
 */
router.post("/reports", requireUserAuth, asyncHandler(reportPartner));

export default router;
