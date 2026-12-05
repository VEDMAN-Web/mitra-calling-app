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
 *       400:
 *         description: status must be open or resolved
 */
router.get("/reports", asyncHandler(listReports));

/**
 * @openapi
 * /admin/reports/{id}/resolve:
 *   post:
 *     summary: Mark a report as resolved
 *     description: Marks that an admin has looked into this report and handled it, so it drops off the open reports queue.
 *     tags: [Admin Reports]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the report.
 *     responses:
 *       200:
 *         description: Report resolved
 *       400:
 *         description: Invalid report id
 *       404:
 *         description: Report not found
 */
router.post("/reports/:id/resolve", asyncHandler(resolveReport));

export default router;
