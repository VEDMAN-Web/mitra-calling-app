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
 *     summary: List reports from partners about users
 *     tags: [Admin Reports]
 *     parameters:
 *       - in: query
 *         name: status
 *         schema: { type: string, enum: [open, resolved] }
 *     responses:
 *       200:
 *         description: Reports with partner and user names
 *       400:
 *         description: status must be open or resolved
 */
router.get("/reports", asyncHandler(listReports));

/**
 * @openapi
 * /admin/reports/{id}/resolve:
 *   post:
 *     summary: Mark a report as resolved
 *     tags: [Admin Reports]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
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
