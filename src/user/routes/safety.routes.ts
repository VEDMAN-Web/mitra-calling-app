import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { blockPartner, reportPartner } from "../controllers/safety.controller";

const router = Router();
router.use(requireUserAuth);

/**
 * @openapi
 * /users/blocks/{partnerId}:
 *   post:
 *     summary: Block a partner (idempotent)
 *     description: A blocked partner cannot call, message or appear in this user's discover feed. The partner is not told about the block.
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
router.post("/blocks/:partnerId", asyncHandler(blockPartner));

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
router.post("/reports", asyncHandler(reportPartner));

export default router;
