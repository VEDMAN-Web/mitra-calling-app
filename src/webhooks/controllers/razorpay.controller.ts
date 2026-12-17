import { Request, Response } from "express";
import { Types } from "mongoose";
import { PaymentOrder } from "../../models/PaymentOrder";
import { WithdrawalRequest } from "../../models/WithdrawalRequest";
import { HttpError } from "../../common/utils/HttpError";
import { webhookConfigured, isValidWebhookSignature } from "../../common/utils/razorpay";
import { creditPaidOrder } from "../../user/controllers/razorpay.controller";
import { finalizePaidWithdrawal, finalizeRejectedWithdrawal } from "../../shared/services/wallet.service";

type RazorpayPayoutWebhookEntity = {
  id?: string;
  utr?: string | null;
  reference_id?: string | null;
  failure_reason?: string | null;
  status?: string;
};

async function findWithdrawalForPayout(payout: RazorpayPayoutWebhookEntity) {
  if (payout.id) {
    const byPayoutId = await WithdrawalRequest.findOne({ razorpayPayoutId: payout.id });
    if (byPayoutId) return byPayoutId;
  }
  if (payout.reference_id && Types.ObjectId.isValid(payout.reference_id)) {
    return WithdrawalRequest.findById(payout.reference_id);
  }
  return null;
}

// Called by Razorpay's servers, not the app. Handles both diamond purchase captures
// (payment.captured) and RazorpayX partner payout lifecycle events (payout.*).
export async function handleRazorpayWebhook(req: Request, res: Response) {
  if (!webhookConfigured()) throw new HttpError(503, "Webhook is not configured");

  const signature = req.headers["x-razorpay-signature"];
  if (!req.rawBody || typeof signature !== "string" || !isValidWebhookSignature(req.rawBody, signature)) {
    throw new HttpError(400, "Invalid webhook signature");
  }

  const body = req.body as {
    event?: string;
    payload?: {
      payment?: { entity?: { id: string; order_id: string; amount: number; currency: string } };
      payout?: { entity?: RazorpayPayoutWebhookEntity };
    };
  };
  const payment = body.payload?.payment?.entity;

  if (body.event === "payment.captured" && payment) {
    const order = await PaymentOrder.findOne({ providerOrderId: payment.order_id });
    if (order && payment.amount === order.amountPaise && payment.currency === "INR") {
      await creditPaidOrder(order, payment.id);
    }
  }

  const payout = body.payload?.payout?.entity;
  if (payout && body.event?.startsWith("payout.")) {
    const withdrawal = await findWithdrawalForPayout(payout);
    if (withdrawal && (withdrawal.status === "requested" || withdrawal.status === "processing")) {
      try {
        if (body.event === "payout.processed") {
          await finalizePaidWithdrawal(
            String(withdrawal._id),
            payout.utr || payout.id || "razorpayx",
            "razorpayx_webhook"
          );
        } else if (
          body.event === "payout.failed" ||
          body.event === "payout.reversed" ||
          body.event === "payout.rejected"
        ) {
          await finalizeRejectedWithdrawal(
            String(withdrawal._id),
            payout.failure_reason || `RazorpayX ${body.event}`,
            "razorpayx_webhook"
          );
        }
      } catch (err) {
        // Concurrent duplicate delivery already finalized this withdrawal; still ack 200 so Razorpay stops retrying.
        if (!(err instanceof HttpError && err.status === 409)) throw err;
      }
    }
  }

  // Always ack with 200 once the signature checks out, even for events we don't act
  // on - otherwise Razorpay keeps retrying.
  res.json({ received: true });
}
