// Checks the admin list of everyone who paid: only money that is in our live Razorpay account is counted.
// Calls to Razorpay are faked. Works in a new database of its own, never in the one of .env. Run with: npx tsx tests/buyers.unit.ts
import "dotenv/config";
process.env.RAZORPAY_KEY_ID = "rzp_live_unit";
process.env.RAZORPAY_KEY_SECRET = "unit_test_secret";
import assert from "assert";
import { EventEmitter } from "events";
import https from "https";
import mongoose, { Types } from "mongoose";
import { listBuyers } from "../src/admin/controllers/buyers.controller";
import { PaymentOrder } from "../src/models/PaymentOrder";
import { User } from "../src/models/User";

const HOUR = 60 * 60 * 1000;
const stamp = Date.now();
const live: string[] = []; // order ids the fake Razorpay account knows
let asked = 0;
let down = false;
(https as any).request = (_options: object, done: (res: EventEmitter & { statusCode?: number }) => void) => {
  asked++;
  const req: any = new EventEmitter();
  req.write = () => undefined;
  req.end = () =>
    setImmediate(() => {
      const res: any = new EventEmitter();
      res.statusCode = down ? 500 : 200;
      done(res);
      res.emit("data", JSON.stringify(down ? { error: {} } : { count: live.length, items: live.map((order_id) => ({ id: "pay", order_id })) }));
      res.emit("end");
    });
  return req;
};

async function main(): Promise<void> {
  await mongoose.connect(process.env.MONGODB_URI!, { dbName: `unit_buyers_${stamp}` });
  const [ann, tester] = await User.create([{ name: "Ann" }, { name: "Tester" }]);
  const pay = async (userId: Types.ObjectId, id: string, hoursAgo: number, rupees: number, provider = "razorpay") => {
    const at = new Date(Date.now() - hoursAgo * HOUR);
    const o = await PaymentOrder.create({ userId, packageId: new Types.ObjectId(), diamonds: 100, amountPaise: rupees * 100, provider, providerOrderId: `${stamp}_${id}`, status: "paid", paidAt: at });
    await PaymentOrder.collection.updateOne({ _id: o._id }, { $set: { createdAt: at } });
  };
  const list = async () => {
    let body: any;
    await listBuyers({} as any, { json: (b: unknown) => (body = b) } as any);
    return body;
  };

  await pay(ann._id, "real", 50, 49);
  await pay(ann._id, "other", 30, 399);
  await pay(ann._id, "play", 3, 199, "google_play");
  await pay(tester._id, "test", 40, 199);
  await pay(tester._id, "playtest", 20, 0, "google_play");
  live.push(`${stamp}_real`);

  down = true;
  await assert.rejects(list, /Razorpay did not answer/, "no total when Razorpay does not answer");
  down = false;

  let b = await list();
  assert.deepEqual(b.totals.earned, { INR: 248 }, "only the real Razorpay payment and the Google Play payment count");
  assert.deepEqual([b.totals.people, b.totals.again], [1, 1]);
  const row = (name: string) => b.rows.find((r: any) => r.name === name);
  assert.deepEqual([row("Ann").test, row("Ann").paid, row("Ann").events.filter((e: any) => e.test).length], [false, { INR: 248 }, 1]);
  assert.deepEqual([row("Tester").test, row("Tester").paid], [true, {}]);

  const before = asked;
  await list();
  assert.equal(asked, before, "known orders are not asked again");

  await pay(tester._id, "fresh", 0, 49);
  b = await list();
  assert.equal(row("Tester").test, false, "a payment from just now counts, even when Razorpay's list is late");

  assert.equal(mongoose.connection.name, `unit_buyers_${stamp}`);
  await mongoose.connection.dropDatabase();
  await mongoose.disconnect();
  console.log("buyers.unit: all checks passed");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
