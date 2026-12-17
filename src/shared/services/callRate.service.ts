import { CallRate } from "../../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL, PARTNER_INR_PER_CALL_DIAMOND } from "../../config/diamondPackages";
import { PARTNER_INR_PER_GIFT_DIAMOND } from "../../config/gifts";

export interface CallRatesConfig {
  ratePerMinute: number;
  partnerInrPerCallDiamond: number;
  partnerInrPerGiftDiamond: number;
}

// Singleton settings doc. Falls back to built-in defaults until an admin sets values.
export async function getCallRates(): Promise<CallRatesConfig> {
  const rate = await CallRate.findOne();
  return {
    ratePerMinute: rate?.ratePerMinute ?? DIAMONDS_PER_MINUTE_CALL,
    partnerInrPerCallDiamond: rate?.partnerInrPerCallDiamond ?? PARTNER_INR_PER_CALL_DIAMOND,
    partnerInrPerGiftDiamond: rate?.partnerInrPerGiftDiamond ?? PARTNER_INR_PER_GIFT_DIAMOND,
  };
}

export async function getRatePerMinute(): Promise<number> {
  const rates = await getCallRates();
  return rates.ratePerMinute;
}

export async function getPartnerInrPerGiftDiamond(): Promise<number> {
  const rates = await getCallRates();
  return rates.partnerInrPerGiftDiamond;
}
