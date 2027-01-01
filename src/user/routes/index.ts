import { Router } from "express";
import authRoutes from "./auth.routes";
import profileRoutes from "./profile.routes";
import safetyRoutes from "./safety.routes";
import discoverRoutes from "./discover.routes";
import giftRoutes from "./gift.routes";
import chatRoutes from "./chat.routes";
import diamondsRoutes from "./diamonds.routes";
import callsRoutes from "./calls.routes";
import quickMessagesRoutes from "./quickMessages.routes";
import appLinksRoutes from "./appLinks.routes";

const router = Router();

router.use("/auth", authRoutes);
// Safety first: GET /users/blocks would otherwise be taken by the profile route GET /users/:id.
router.use("/users", safetyRoutes);
router.use("/users", profileRoutes);
router.use("/discover", discoverRoutes);
router.use("/discover", giftRoutes);
router.use("/chats", chatRoutes);
router.use("/diamonds", diamondsRoutes);
router.use("/calls", callsRoutes);
router.use("/quick-messages", quickMessagesRoutes);
router.use("/app-links", appLinksRoutes);

export default router;
