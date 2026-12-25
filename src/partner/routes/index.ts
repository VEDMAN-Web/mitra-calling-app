import { Router } from "express";
import authRoutes from "./auth.routes";
import profileRoutes from "./profile.routes";
import attendanceRoutes from "./attendance.routes";
import earningsRoutes from "./earnings.routes";
import walletRoutes from "./wallet.routes";
import callsRoutes from "./calls.routes";
import chatRoutes from "./chat.routes";
import notificationsRoutes from "./notifications.routes";
import safetyRoutes from "./safety.routes";
import usersRoutes from "./users.routes";
import appLinksRoutes from "./appLinks.routes";
import uploadLimitsRoutes from "./uploadLimits.routes";

const router = Router();

router.use("/auth", authRoutes);
// Public, so it must come before the routers below that call router.use(requirePartnerAuth).
router.use("/app-links", appLinksRoutes);
router.use("/", profileRoutes);
router.use("/", usersRoutes);
router.use("/", attendanceRoutes);
router.use("/", earningsRoutes);
router.use("/", walletRoutes);
router.use("/", callsRoutes);
router.use("/", chatRoutes);
router.use("/notifications", notificationsRoutes);
router.use("/", safetyRoutes);
router.use("/", uploadLimitsRoutes);

export default router;
