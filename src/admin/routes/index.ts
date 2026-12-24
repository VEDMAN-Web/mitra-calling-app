import { Router } from "express";
import partnersRoutes from "./partners.routes";
import usersRoutes from "./users.routes";
import reportsRoutes from "./reports.routes";
import withdrawalsRoutes from "./withdrawals.routes";
import payoutAccountsRoutes from "./payoutAccounts.routes";
import diamondPackagesRoutes from "./diamondPackages.routes";
import callRatesRoutes from "./callRates.routes";
import chatsRoutes from "./chats.routes";
import callsRoutes from "./calls.routes";
import appLinksRoutes from "./appLinks.routes";
import moderationSettingsRoutes from "./moderationSettings.routes";
import callEmojisRoutes from "./callEmojis.routes";
import quickMessagesRoutes from "./quickMessages.routes";
import storageRoutes from "./storage.routes";
import dashboardRoutes from "./dashboard.routes";
import razorpayRoutes from "./razorpay.routes";

const router = Router();

router.use("/", partnersRoutes);
router.use("/", usersRoutes);
router.use("/", reportsRoutes);
router.use("/", withdrawalsRoutes);
router.use("/", payoutAccountsRoutes);
router.use("/", diamondPackagesRoutes);
router.use("/", callRatesRoutes);
router.use("/", chatsRoutes);
router.use("/", callsRoutes);
router.use("/", appLinksRoutes);
router.use("/", moderationSettingsRoutes);
router.use("/", callEmojisRoutes);
router.use("/", quickMessagesRoutes);
router.use("/", storageRoutes);
router.use("/", dashboardRoutes);
router.use("/", razorpayRoutes);

export default router;
