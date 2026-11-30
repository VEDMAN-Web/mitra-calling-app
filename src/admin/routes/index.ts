import { Router } from "express";
import partnersRoutes from "./partners.routes";
import usersRoutes from "./users.routes";
import reportsRoutes from "./reports.routes";

const router = Router();

router.use("/", partnersRoutes);
router.use("/", usersRoutes);
router.use("/", reportsRoutes);

export default router;
