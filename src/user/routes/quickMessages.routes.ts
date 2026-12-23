import { Request, Response, Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listActiveQuickMessages } from "../../shared/services/quickMessage.service";

const router = Router();
router.use(requireUserAuth);

/**
 * @openapi
 * /quick-messages:
 *   get:
 *     summary: List active quick messages configured by admin
 *     description: Returns the active preset messages configured from the Admin panel, ordered by sortOrder and creation time.
 *     tags: [Quick Messages]
 *     responses:
 *       200:
 *         description: Active quick message list
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 messages:
 *                   type: array
 *                   items:
 *                     type: string
 */
router.get(
  "/",
  asyncHandler(async (_req: Request, res: Response) => {
    const messages = await listActiveQuickMessages();
    res.json({ messages });
  })
);

export default router;
