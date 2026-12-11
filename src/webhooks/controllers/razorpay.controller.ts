import { Request, Response } from "express";
import { PaymentOrder } from "../../models/PaymentOrder";
import { HttpError } from "../../common/utils/HttpError";
import { webhookConfigured, isValidWebhookSignature } from "../../common/utils/razorpay";
import { creditPaidOrder } from "../../user/controllers/razorpay.controller";

// Called by Razorpay's servers, not the app. This is the reliable path for crediting
// diamonds: POST /diamonds/razorpay/verify only fires if the app is alive to call it,
// but Razorpay sends this regardless of what the app does. creditPaidOrder() is
// idempotent, so it's safe for this and /verify to both land for the same order.
export async function handleRazorpayWebhook(req: Request, res: Response) {
  if (!webhookConfigured()) throw new HttpError(503, "Webhook is not configured");

  const signature = req.headers["x-razorpay-signature"];
  if (!req.rawBody || typeof signature !== "string" || !isValidWebhookSignature(req.rawBody, signature)) {
    throw new HttpError(400, "Invalid webhook signature");
  }

  const body = req.body as {
    event?: string;
    payload?: { payment?: { entity?: { id: string; order_id: string; amount: number; currency: string } } };
  };
  const payment = body.payload?.payment?.entity;

  if (body.event === "payment.captured" && payment) {
    const order = await PaymentOrder.findOne({ providerOrderId: payment.order_id });
    if (order && payment.amount === order.amountPaise && payment.currency === "INR") {
      await creditPaidOrder(order, payment.id);
    }
  }

  // Always ack with 200 once the signature checks out, even for events we don't act
  // on - otherwise Razorpay keeps retrying.
  res.json({ received: true });
}
