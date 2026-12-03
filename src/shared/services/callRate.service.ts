import { CallRate } from "../../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL } from "../../config/diamondPackages";

// Singleton settings doc. Falls back to the old fixed rate until an admin sets one.
export async function getCallRates(): Promise<{ vipRatePerMinute: number; normalRatePerMinute: number }> {
  const rate = await CallRate.findOne();
  return {
    vipRatePerMinute: rate?.vipRatePerMinute ?? DIAMONDS_PER_MINUTE_CALL,
    normalRatePerMinute: rate?.normalRatePerMinute ?? DIAMONDS_PER_MINUTE_CALL,
  };
}

export async function getRatePerMinute(isVip: boolean): Promise<number> {
  const rates = await getCallRates();
  return isVip ? rates.vipRatePerMinute : rates.normalRatePerMinute;
}
