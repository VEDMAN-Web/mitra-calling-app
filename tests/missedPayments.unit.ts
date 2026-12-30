// Checks for payments that reached Razorpay but were never confirmed by the app or the webhook.
// Calls to Razorpay are faked. Uses the local test database from .env. Run with: npx tsx tests/missedPayments.unit.ts
import "dotenv/config";
process.env.RAZORPAY_KEY_ID = "rzp_test_key";
process.env.RAZORPAY_KEY_SECRET = "unit_test_secret";
import assert from "assert";
import mongoose, { Types } from "mongoose";
import { creditPaidOrder } from "../src/user/controllers/razorpay.controller";
import { creditMissedPaymentsOnce } from "../src/shared/services/missedPayments.service";
import { PaymentOrder } from "../src/models/PaymentOrder";
import { Transaction } from "../src/models/Transaction";
import { User } from "../src/models/User";

const stamp = Date.now();
const minutesAgo = (n: number) => new Date(Date.now() - n * 60 * 1000);

async function main(): Promise<void> {
  await mongoose.connect(process.env.MONGODB_URI!);
  const user = await User.create({ name: "Unit missed", diamondBalance: 0 });
  const payments: Record<string, any[]> = {};
  const asked: string[] = [];
  const captured: string[] = [];

  const add = async (name: string, ageMinutes: number, items: object[] | null) => {
    const providerOrderId = `order_${stamp}_${name}`;
    const order = await PaymentOrder.create({
      userId: user._id,
      packageId: new Types.ObjectId(),
      diamonds: 100,
      amountPaise: 4900,
      provider: "razorpay",
      providerOrderId,
    });
    await PaymentOrder.collection.updateOne({ _id: order._id }, { $set: { createdAt: minutesAgo(ageMinutes) } });
    if (items) payments[providerOrderId] = items.map((p, i) => ({ id: `pay_${name}_${i}`, amount: 4900, currency: "INR", ...p }));
    return order;
  };
  const run = () =>
    creditMissedPaymentsOnce(
      async (id) => {
        asked.push(id.replace(`order_${stamp}_`, ""));
        if (!payments[id]) throw new Error("status 400");
        return { entity: "collection", count: payments[id].length, items: payments[id] };
      },
      async (id, amount) => {
        captured.push(id);
        return { id, order_id: "", amount, currency: "INR", status: "captured" };
      }
    );
  const state = async (name: string) => (await PaymentOrder.findOne({ providerOrderId: `order_${stamp}_${name}` }))!.status;
  const balance = async () => (await User.findById(user._id))!.diamondBalance;

  await add("oldaccount", 30, null); // Razorpay does not know this order: must not stop the others
  await add("paid", 10, [{ status: "failed" }, { status: "captured" }]);
  await add("held", 10, [{ status: "authorized" }]);
  await add("failed", 10, [{ status: "failed" }]);
  await add("wrong", 10, [{ status: "captured", amount: 100 }]);
  await add("nothing", 10, []);
  await add("fresh", 1, [{ status: "captured" }]);
  await add("ancient", 60 * 25, [{ status: "captured" }]);

  await run();
  assert.equal(await balance(), 200, "only the captured and the held payment add diamonds");
  assert.equal(await state("paid"), "paid");
  assert.equal(await state("held"), "paid");
  assert.deepEqual(captured, ["pay_held_0"]);
  for (const name of ["oldaccount", "failed", "wrong", "nothing", "fresh", "ancient"]) assert.equal(await state(name), "created", name);
  assert.deepEqual(asked.sort(), ["failed", "held", "nothing", "oldaccount", "paid", "wrong"]);

  await run();
  assert.equal(await balance(), 200, "a second check adds nothing");

  // The app, the webhook and this check all arriving at the same moment.
  const race = await add("race", 10, [{ status: "captured" }]);
  await Promise.all([run(), creditPaidOrder(race, "pay_race_0"), run(), creditPaidOrder(race, "pay_race_0")]);
  assert.equal(await balance(), 300, "one payment adds one pack, whoever is first");
  assert.equal(await Transaction.countDocuments({ userId: user._id }), 3);

  await PaymentOrder.deleteMany({ userId: user._id });
  await Transaction.deleteMany({ userId: user._id });
  await User.deleteOne({ _id: user._id });
  await mongoose.disconnect();
  console.log("missedPayments.unit: all checks passed");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
