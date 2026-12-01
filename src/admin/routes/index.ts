import { Router } from "express";
import partnersRoutes from "./partners.routes";
import usersRoutes from "./users.routes";
import reportsRoutes from "./reports.routes";
import withdrawalsRoutes from "./withdrawals.routes";
import payoutAccountsRoutes from "./payoutAccounts.routes";

const router = Router();

router.use("/", partnersRoutes);
router.use("/", usersRoutes);
router.use("/", reportsRoutes);
router.use("/", withdrawalsRoutes);
router.use("/", payoutAccountsRoutes);

export default router;
