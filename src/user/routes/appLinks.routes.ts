import { Router } from "express";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { publicAppLinksFor } from "../../shared/controllers/appLinks.controller";

const router = Router();

/**
 * @openapi
 * /app-links:
 *   get:
 *     summary: Terms & Conditions, Privacy Policy and Help & Support links (user app)
 *     description: Public (no login needed), so it also works before login. Returns only the user app's three links. Admin can change them, so fetch on screen open instead of hardcoding. The partner app has its own endpoint, GET /partners/app-links.
 *     tags: [App Links]
 *     security: []
 *     responses:
 *       200:
 *         description: The user app's links
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 links: { $ref: '#/components/schemas/AppLinkSet' }
 */
router.get("/", asyncHandler(publicAppLinksFor("user")));

export default router;
