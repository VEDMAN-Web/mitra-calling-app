import { PaymentOrder } from "../../models/PaymentOrder";
import { googlePlayConfigured, playErrorStatus, reportExternalSale } from "../../common/utils/googlePlay";

const REPORT_EVERY_MS = 5 * 60 * 1000;

// Reports to Google the Razorpay sales that started on Google's payment choice screen. A sale that
// could not be reported stays unmarked and is tried again on the next run.
export async function reportPlaySalesOnce(): Promise<void> {
  if (!googlePlayConfigured()) return;
  const orders = await PaymentOrder.find({
    provider: "razorpay",
    status: "paid",
    playToken: { $exists: true },
    playReportedAt: { $exists: false },
  }).limit(200);

  for (const order of orders) {
    try {
      await reportExternalSale({
        id: String(order._id),
        token: order.playToken!,
        amountPaise: order.amountPaise,
        paidAt: order.paidAt!,
      });
    } catch (err) {
      // 409: Google already has this sale, only our mark is missing.
      if (playErrorStatus(err) !== 409) {
        console.error(`Google Play: could not report sale ${order._id}`, (err as Error).message);
        continue;
      }
    }
    await PaymentOrder.updateOne({ _id: order._id }, { $set: { playReportedAt: new Date() } });
  }
}

export function startPlayReporting(): NodeJS.Timeout {
  return setInterval(() => {
    reportPlaySalesOnce().catch((err) => console.error("Google Play: reporting failed", err));
  }, REPORT_EVERY_MS);
}
