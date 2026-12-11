import { Router } from "express";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { handleRazorpayWebhook } from "../controllers/razorpay.controller";

// Server-to-server endpoints called by third parties (Razorpay), never by the app.
// No auth middleware here - the request is authenticated by its signature instead.
const router = Router();

router.post("/razorpay", asyncHandler(handleRazorpayWebhook));

export default router;
