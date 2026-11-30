// Gives a partnerCode (PRT + 5 digits) to every partner who does not have one yet.
// Run only against a local database. The server admin runs it on the real database.
import "dotenv/config";
import mongoose from "mongoose";
import { Partner, generateUniquePartnerCode } from "../models/Partner";

async function main(): Promise<void> {
  const uri = process.env.MONGODB_URI;
  if (!uri) throw new Error("MONGODB_URI is not set");
  await mongoose.connect(uri);

  const partners = await Partner.find({ partnerCode: null }).select("_id");
  for (const partner of partners) {
    const partnerCode = await generateUniquePartnerCode();
    await Partner.updateOne({ _id: partner._id }, { $set: { partnerCode } });
  }
  console.log(`Backfilled partnerCode for ${partners.length} partner(s)`);

  await mongoose.disconnect();
}

main().catch((err) => {
  console.error("Backfill failed", err);
  process.exit(1);
});
