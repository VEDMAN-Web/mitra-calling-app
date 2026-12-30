import { PaymentOrder } from "../../models/PaymentOrder";
import { capturePayment, listOrderPayments, razorpayConfigured } from "../../common/utils/razorpay";
import { creditPaidOrder } from "../../user/controllers/razorpay.controller";

const CHECK_EVERY_MS = 5 * 60 * 1000;
const MIN_AGE_MS = 2 * 60 * 1000; // leave a purchase that is still going on alone
const MAX_AGE_MS = 24 * 60 * 60 * 1000;

// Asks Razorpay about recent orders that are still unpaid here, and adds the diamonds if the money did
// arrive: the app closed before it could tell us, and Razorpay's webhook did not come either.
// The two calls to Razorpay can be replaced in tests.
export async function creditMissedPaymentsOnce(list = listOrderPayments, capture = capturePayment): Promise<void> {
  if (!razorpayConfigured()) return;
  const now = Date.now();
  const orders = await PaymentOrder.find({
    provider: "razorpay",
    status: "created",
    createdAt: { $gte: new Date(now - MAX_AGE_MS), $lte: new Date(now - MIN_AGE_MS) },
  }).limit(200);

  for (const order of orders) {
    try {
      const { items } = await list(order.providerOrderId);
      const matches = items.filter((p) => p.amount === order.amountPaise && p.currency === "INR");
      let payment = matches.find((p) => p.status === "captured") ?? matches.find((p) => p.status === "authorized");
      if (payment?.status === "authorized") payment = await capture(payment.id, order.amountPaise);
      if (payment?.status !== "captured") continue;
      const { credited } = await creditPaidOrder(order, payment.id);
      if (credited) console.log(`Razorpay: added missed diamonds for order ${order.providerOrderId}`);
    } catch (err) {
      console.error(`Razorpay: could not check order ${order.providerOrderId}`, (err as Error).message);
    }
  }
}

export function startMissedPaymentCheck(): NodeJS.Timeout {
  return setInterval(() => {
    creditMissedPaymentsOnce().catch((err) => console.error("Razorpay: missed payment check failed", err));
  }, CHECK_EVERY_MS);
}
