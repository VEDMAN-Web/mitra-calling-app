import { CallRate } from "../../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL, PARTNER_INR_PER_CALL_DIAMOND } from "../../config/diamondPackages";
import { PARTNER_INR_PER_GIFT_DIAMOND } from "../../config/gifts";
import { DEFAULT_REAL_PARTNER_UNARCHIVE_HOURS } from "../../config/presence";

export const DEFAULT_CHAT_IMAGE_MAX_MB = 3;
export const MAX_CHAT_IMAGE_MAX_MB = 50;

export interface CallRatesConfig {
  ratePerMinute: number;
  partnerInrPerCallDiamond: number;
  partnerInrPerGiftDiamond: number;
  realPartnerUnarchiveHours: number;
  chatImageMaxMb: number;
}

// Singleton settings doc. Falls back to built-in defaults until an admin sets values.
export async function getCallRates(): Promise<CallRatesConfig> {
  const rate = await CallRate.findOne();
  return {
    ratePerMinute: rate?.ratePerMinute ?? DIAMONDS_PER_MINUTE_CALL,
    partnerInrPerCallDiamond: rate?.partnerInrPerCallDiamond ?? PARTNER_INR_PER_CALL_DIAMOND,
    partnerInrPerGiftDiamond: rate?.partnerInrPerGiftDiamond ?? PARTNER_INR_PER_GIFT_DIAMOND,
    realPartnerUnarchiveHours: rate?.realPartnerUnarchiveHours ?? DEFAULT_REAL_PARTNER_UNARCHIVE_HOURS,
    chatImageMaxMb: rate?.chatImageMaxMb ?? DEFAULT_CHAT_IMAGE_MAX_MB,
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

export async function getRealPartnerUnarchiveMs(): Promise<number> {
  const rates = await getCallRates();
  return rates.realPartnerUnarchiveHours * 60 * 60 * 1000;
}

export async function getChatImageMaxMb(): Promise<number> {
  const rates = await getCallRates();
  return rates.chatImageMaxMb;
}
