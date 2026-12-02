// Seeds the DiamondPackage collection with the packages that used to be hardcoded in
// src/config/diamondPackages.ts. Idempotent - upserts by `id`, safe to re-run.
// Run with: npx tsx src/scripts/seedDiamondPackages.ts
import "dotenv/config";
import mongoose from "mongoose";
import { DiamondPackage } from "../models/DiamondPackage";

const PACKAGES = [
  { id: "starter", diamonds: 100, label: "Starter", priceInr: 49 },
  { id: "popular", diamonds: 250, label: "Popular", priceInr: 99 },
  { id: "extra_value", diamonds: 600, label: "Extra Value", priceInr: 199, bestValue: true },
  { id: "super_pack", diamonds: 1500, label: "Super Pack", priceInr: 399, vipUnlock: true },
  { id: "mega_pack", diamonds: 3000, label: "Mega Pack", priceInr: 699, vipUnlock: true },
  { id: "ultimate_pack", diamonds: 7000, label: "Ultimate Pack", priceInr: 1499, vipUnlock: true },
];

async function main() {
  await mongoose.connect(process.env.MONGODB_URI!);

  for (const pkg of PACKAGES) {
    await DiamondPackage.updateOne({ id: pkg.id }, { $setOnInsert: pkg }, { upsert: true });
    console.log(`ok: ${pkg.id}`);
  }

  await mongoose.disconnect();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
