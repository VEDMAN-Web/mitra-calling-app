// Seeds the CallRate collection with the default per-minute rates (same value the old
// DIAMONDS_PER_MINUTE_CALL constant used). Idempotent - only inserts if no doc exists yet.
// Run with: npx tsx src/scripts/seedCallRates.ts
import "dotenv/config";
import mongoose from "mongoose";
import { CallRate } from "../models/CallRate";
import { DIAMONDS_PER_MINUTE_CALL } from "../config/diamondPackages";

async function main() {
  await mongoose.connect(process.env.MONGODB_URI!);

  await CallRate.updateOne(
    {},
    { $setOnInsert: { vipRatePerMinute: DIAMONDS_PER_MINUTE_CALL, normalRatePerMinute: DIAMONDS_PER_MINUTE_CALL } },
    { upsert: true }
  );
  console.log("ok: call rates");

  await mongoose.disconnect();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
