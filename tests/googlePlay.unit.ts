// Checks for Google Play purchases and for reporting Razorpay sales to Google. Calls to Google are faked.
// Uses the local test database from .env. Run with: npx tsx tests/googlePlay.unit.ts
import "dotenv/config";
process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_FILE = "unit-test-not-read";
import assert from "assert";
import mongoose, { Types } from "mongoose";
import { listPackages, purchasePackage } from "../src/user/controllers/diamonds.controller";
import { verifyGooglePlayPurchase } from "../src/user/controllers/googlePlay.controller";
import { creditPaidOrder } from "../src/user/controllers/razorpay.controller";
import { reportPlaySalesOnce } from "../src/shared/services/playReporting.service";
import { PlayPurchase, setPlayRequestForTests } from "../src/common/utils/googlePlay";
import { DiamondPackage } from "../src/models/DiamondPackage";
import { PaymentOrder } from "../src/models/PaymentOrder";
import { Transaction } from "../src/models/Transaction";
import { User } from "../src/models/User";
import { HttpError } from "../src/common/utils/HttpError";

const results: boolean[] = [];
async function check(name: string, fn: () => Promise<void>): Promise<void> {
  try {
    await fn();
    results.push(true);
    console.log(`PASS ${name}`);
  } catch (err) {
    results.push(false);
    console.log(`FAIL ${name}: ${(err as Error).message}`);
  }
}

const stamp = Date.now();
const productId = `unit_pack_${stamp}`;
const calls: { method: string; url: string; body?: any }[] = [];
let purchase: PlayPurchase = {};
let failWith: number | undefined;

function googleError(status: number) {
  return Object.assign(new Error(`status ${status}`), { response: { status } });
}

async function verify(userId: unknown, purchaseToken: string): Promise<any> {
  let body: any;
  const res = { json: (value: unknown) => (body = value) } as any;
  await verifyGooglePlayPurchase({ userId: String(userId), body: { productId, purchaseToken } } as any, res);
  return body;
}

async function expectStatus(promise: Promise<unknown>, status: number): Promise<void> {
  const err = await promise.then(
    () => undefined,
    (e) => e
  );
  assert.ok(err instanceof HttpError, `expected HttpError ${status}, got ${err}`);
  assert.equal(err.status, status);
}

const consumed = () => calls.filter((c) => c.url.endsWith(":consume")).length;
const balance = async (id: unknown) => (await User.findById(id))!.diamondBalance;

async function main(): Promise<void> {
  await mongoose.connect(process.env.MONGODB_URI!);
  await PaymentOrder.init();
  setPlayRequestForTests(async (method, url, body) => {
    calls.push({ method, url, body });
    if (failWith) throw googleError(failWith);
    return (method === "GET" ? purchase : {}) as any;
  });
  const pack = await DiamondPackage.create({ id: productId, diamonds: 100, label: "Unit", priceInr: 49 });
  const [a, b] = await User.create([
    { name: "Unit A", diamondBalance: 5 },
    { name: "Unit B", diamondBalance: 7 },
  ]);
  const token = `token_${stamp}`;

  await check("a paid purchase adds the pack once, then is marked as used", async () => {
    purchase = { purchaseState: 0, consumptionState: 0, orderId: "GPA.1", obfuscatedExternalAccountId: String(a._id) };
    const body = await verify(a._id, token);
    assert.equal(body.diamondBalance, 105);
    assert.equal(body.diamondsAdded, 100);
    assert.equal(consumed(), 1);
    const order = await PaymentOrder.findOne({ providerOrderId: token });
    assert.equal(order!.provider, "google_play");
    assert.equal(order!.status, "paid");
    assert.equal(order!.amountPaise, 4900);
    assert.equal(order!.providerPaymentId, "GPA.1");
    const rows = await Transaction.find({ userId: a._id });
    assert.equal(rows.length, 1);
    assert.equal((rows[0].meta as any).provider, "google_play");
  });

  await check("the same purchase sent again adds nothing", async () => {
    purchase = { ...purchase, consumptionState: 1 };
    assert.equal((await verify(a._id, token)).diamondBalance, 105);
    assert.equal(consumed(), 1);
  });

  await check("the same purchase sent 8 times at once adds one pack", async () => {
    purchase = { purchaseState: 0, consumptionState: 0, orderId: "GPA.2", obfuscatedExternalAccountId: String(a._id) };
    await Promise.all(Array.from({ length: 8 }, () => verify(a._id, `${token}_same`)));
    assert.equal(await balance(a._id), 205);
  });

  await check("diamonds go to the account that paid, not to whoever is signed in", async () => {
    purchase = { purchaseState: 0, consumptionState: 0, orderId: "GPA.3", obfuscatedExternalAccountId: String(a._id) };
    const body = await verify(b._id, `${token}_other`);
    assert.equal(body.diamondBalance, 7);
    assert.equal(await balance(a._id), 305);
    assert.equal(await balance(b._id), 7);
  });

  await check("pending, cancelled and unknown purchases add nothing", async () => {
    const before = consumed();
    purchase = { purchaseState: 2 };
    await expectStatus(verify(a._id, `${token}_pending`), 402);
    purchase = { purchaseState: 1 };
    await expectStatus(verify(a._id, `${token}_cancelled`), 400);
    failWith = 404;
    await expectStatus(verify(a._id, `${token}_fake`), 400);
    failWith = undefined;
    assert.equal(await balance(a._id), 305);
    assert.equal(consumed(), before);
    assert.equal(await PaymentOrder.countDocuments({ providerOrderId: /_(pending|cancelled|fake)$/ }), 0);
  });

  await check("a test purchase gives diamonds but counts no money", async () => {
    purchase = { purchaseState: 0, consumptionState: 0, purchaseType: 0, obfuscatedExternalAccountId: String(b._id) };
    await verify(b._id, `${token}_test`);
    assert.equal(await balance(b._id), 107);
    assert.equal((await PaymentOrder.findOne({ providerOrderId: `${token}_test` }))!.amountPaise, 0);
  });

  const razorpayOrder = (suffix: string, extra: object) =>
    PaymentOrder.create({
      userId: b._id,
      packageId: pack._id,
      diamonds: 100,
      amountPaise: 4900,
      provider: "razorpay",
      providerOrderId: `order_${stamp}_${suffix}`,
      ...extra,
    });

  await check("only paid Razorpay sales chosen on Google's screen are reported, once", async () => {
    const sale = await razorpayOrder("chosen", { playToken: "ext_token" });
    const direct = await razorpayOrder("direct", {});
    const unpaid = await razorpayOrder("unpaid", { playToken: "ext_token_2" });
    await creditPaidOrder(sale, "pay_1");
    await creditPaidOrder(direct, "pay_2");

    calls.length = 0;
    failWith = 500;
    await reportPlaySalesOnce();
    assert.equal((await PaymentOrder.findById(sale._id))!.playReportedAt, undefined, "a failed report stays open");

    failWith = undefined;
    calls.length = 0;
    await reportPlaySalesOnce();
    await reportPlaySalesOnce();
    assert.equal(calls.length, 1);
    assert.ok(calls[0].url.endsWith(`externalTransactionId=${sale._id}`));
    assert.deepEqual(calls[0].body.oneTimeTransaction, { externalTransactionToken: "ext_token" });
    assert.deepEqual(calls[0].body.originalPreTaxAmount, { priceMicros: "49000000", currency: "INR" });
    assert.deepEqual(calls[0].body.originalTaxAmount, { priceMicros: "0", currency: "INR" });
    assert.ok((await PaymentOrder.findById(sale._id))!.playReportedAt);
    assert.equal((await PaymentOrder.findById(unpaid._id))!.playReportedAt, undefined);
  });

  await check("GST is split out when set, and an already reported sale is not sent forever", async () => {
    process.env.SALES_GST_PERCENT = "18";
    const sale = await razorpayOrder("gst", { playToken: "ext_token_3" });
    await creditPaidOrder(sale, "pay_3");
    calls.length = 0;
    failWith = 409;
    await reportPlaySalesOnce();
    failWith = undefined;
    assert.equal(calls[0].body.originalPreTaxAmount.priceMicros, "41530000");
    assert.equal(calls[0].body.originalTaxAmount.priceMicros, "7470000");
    assert.ok((await PaymentOrder.findById(sale._id))!.playReportedAt);
  });

  await check("Google Play shows in the app only when switched on, and free packs are off", async () => {
    let body: any;
    const res = { json: (value: unknown) => (body = value) } as any;
    delete process.env.GOOGLE_PLAY_BILLING_ENABLED;
    await listPackages({} as any, res);
    assert.equal(body.googlePlayBilling, false);
    process.env.GOOGLE_PLAY_BILLING_ENABLED = "true";
    await listPackages({} as any, res);
    assert.equal(body.googlePlayBilling, true);
    delete process.env.FREE_DIAMONDS_ENABLED;
    await expectStatus(purchasePackage({ userId: String(a._id), body: { packageId: String(pack._id) } } as any, res), 403);
  });

  await PaymentOrder.deleteMany({ packageId: pack._id });
  await Transaction.deleteMany({ userId: { $in: [a._id, b._id] } });
  await User.deleteMany({ _id: { $in: [a._id, b._id] } });
  await DiamondPackage.deleteOne({ _id: pack._id });
  await mongoose.disconnect();
  console.log(`googlePlay.unit: ${results.filter(Boolean).length}/${results.length} passed`);
  process.exit(results.every(Boolean) ? 0 : 1);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
