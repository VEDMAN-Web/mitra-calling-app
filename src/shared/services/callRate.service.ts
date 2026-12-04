import { CallRate } from "../../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL } from "../../config/diamondPackages";

// Singleton settings doc. Falls back to the old fixed rate until an admin sets one.
export async function getCallRates(): Promise<{ ratePerMinute: number }> {
  const rate = await CallRate.findOne();
  return {
    ratePerMinute: rate?.ratePerMinute ?? DIAMONDS_PER_MINUTE_CALL,
  };
}

export async function getRatePerMinute(): Promise<number> {
  const rates = await getCallRates();
  return rates.ratePerMinute;
}
