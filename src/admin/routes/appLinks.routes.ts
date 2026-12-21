import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { getAdminAppLinks, updateAdminAppLinks } from "../controllers/appLinks.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/app-links:
 *   get:
 *     summary: Get the Terms / Privacy / Help links of both apps
 *     description: Returns the 6 links the user app and the partner app open (stored value, or the built-in default when admin has not set one) and when they were last changed.
 *     tags: [Admin App Links]
 *     responses:
 *       200:
 *         description: Current links
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 links: { $ref: '#/components/schemas/AppLinks' }
 *                 updatedAt: { type: string, format: date-time, nullable: true }
 *   put:
 *     summary: Update the Terms / Privacy / Help links
 *     description: Send only the links to change, for example just partner.termsUrl. Every link must be an https URL. The apps pick up the new links on their next GET /app-links.
 *     tags: [Admin App Links]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               user: { $ref: '#/components/schemas/AppLinkSet' }
 *               partner: { $ref: '#/components/schemas/AppLinkSet' }
 *     responses:
 *       200:
 *         description: Updated links (same shape as GET)
 *       400:
 *         description: Unknown key, empty body, or a link that is not a valid https URL
 */
router.get("/app-links", asyncHandler(getAdminAppLinks));
router.put("/app-links", asyncHandler(updateAdminAppLinks));

export default router;
