import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listReports, resolveReport } from "../controllers/reports.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/reports:
 *   get:
 *     summary: List reports (partners about users, and users about partners)
 *     description: Lets an admin review misbehavior flagged either by partners about users (e.g. abusive calls) or by users about partners (e.g. the Help and safety screen), to decide on follow-up action. Each report's reportedBy field says who filed it.
 *     tags: [Admin Reports]
 *     parameters:
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [open, resolved] }
 *         description: Filters to reports with this status. Omit to get both open and resolved reports.
 *     responses:
 *       200:
 *         description: Reports with partner and user names, and who filed each one (reportedBy)
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 reports:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       id: { type: string }
 *                       status: { type: string, enum: [open, resolved] }
 *                       reportedBy: { type: string, enum: [user, partner], description: "Who filed this report." }
 *                       reason: { type: string, enum: [underage, sexual_harassment, abusive, spam, fake_profile, other] }
 *                       note: { type: string, nullable: true }
 *                       partner:
 *                         type: object
 *                         nullable: true
 *                         properties:
 *                           id: { type: string }
 *                           name: { type: string, nullable: true }
 *                       user:
 *                         type: object
 *                         nullable: true
 *                         properties:
 *                           id: { type: string }
 *                           name: { type: string, nullable: true }
 *                       createdAt: { type: string, format: date-time }
 *                       resolvedAt: { type: string, format: date-time, nullable: true }
 *       400:
 *         description: status must be open or resolved
 */
router.get("/reports", asyncHandler(listReports));

/**
 * @openapi
 * /admin/reports/{id}/resolve:
 *   post:
 *     summary: Mark a report as resolved, optionally deleting the reported account
 *     description: >
 *       Marks that an admin has looked into this report and handled it, so it drops off the open reports queue.
 *       Optionally also deletes the reported party's account (the partner's or the user's, chosen via action) as the
 *       resolution itself - this is the same account deletion as DELETE /admin/partners/{id} / DELETE /admin/users/{id},
 *       including removal of their uploaded media, and cannot be undone.
 *     tags: [Admin Reports]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the report.
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               action:
 *                 type: string
 *                 enum: [none, delete_partner, delete_user]
 *                 description: "What to do to the reported account before marking the report resolved. Defaults to none (resolve only)."
 *     responses:
 *       200:
 *         description: Report resolved, with the action that was taken
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 report:
 *                   type: object
 *                   properties:
 *                     id: { type: string }
 *                     status: { type: string, enum: [resolved] }
 *                     resolvedAt: { type: string, format: date-time }
 *                 action: { type: string, enum: [none, delete_partner, delete_user] }
 *       400:
 *         description: Invalid report id, or action is not one of none, delete_partner, delete_user
 *       404:
 *         description: Report not found, or (when deleting) the partner/user was already removed
 */
router.post("/reports/:id/resolve", asyncHandler(resolveReport));

export default router;
