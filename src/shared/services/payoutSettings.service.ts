import { PayoutSettings } from "../../models/PayoutSettings";
import { razorpayXConfigured } from "../../common/utils/razorpay";
import { HttpError } from "../../common/utils/HttpError";
import { logAdminAction } from "./wallet.service";

export interface PayoutSettingsView {
  autoPayoutEnabled: boolean;
  razorpayXConfigured: boolean;
  updatedAt: Date | null;
}

export async function getPayoutSettings(): Promise<PayoutSettingsView> {
  const doc = await PayoutSettings.findOne();
  return {
    autoPayoutEnabled: Boolean(doc?.autoPayoutEnabled),
    razorpayXConfigured: razorpayXConfigured(),
    updatedAt: doc?.updatedAt ?? null,
  };
}

export async function updatePayoutSettings(adminId: string, autoPayoutEnabled: boolean): Promise<PayoutSettingsView> {
  if (autoPayoutEnabled && !razorpayXConfigured()) {
    throw new HttpError(
      400,
      "RazorpayX is not configured on the server (RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET, and RAZORPAYX_ACCOUNT_NUMBER are required)"
    );
  }

  const doc = await PayoutSettings.findOneAndUpdate(
    {},
    { $set: { autoPayoutEnabled, updatedBy: adminId } },
    { new: true, upsert: true }
  );

  await logAdminAction(adminId, "payout_settings_update", "payout_settings", String(doc._id), {
    meta: { autoPayoutEnabled },
  });

  return {
    autoPayoutEnabled: doc.autoPayoutEnabled,
    razorpayXConfigured: razorpayXConfigured(),
    updatedAt: doc.updatedAt ?? null,
  };
}
