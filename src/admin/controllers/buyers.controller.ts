import { Request, Response } from "express";
import { PaymentOrder } from "../../models/PaymentOrder";
import { User } from "../../models/User";
import { HttpError } from "../../common/utils/HttpError";
import { listPayments, razorpayMode } from "../../common/utils/razorpay";

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;
const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const MAX_BUYERS = 2000;
const PAGE_SIZE = 100; // Razorpay's maximum per call
const MAX_PAGES = 50;

type Event = { type: "PACK"; at: Date; product: string; amount: number; currency: string; via: string; order?: string; test: boolean };
type Money = Record<string, number>;

const add = (sums: Money, e: Event) => {
  sums[e.currency] = Math.round(((sums[e.currency] ?? 0) + e.amount) * 100) / 100;
};

// An order does not say which Razorpay key it was paid with. Our live account only knows the orders whose money came to
// us, so that is where we ask. Any other order was paid with a test key or in another Razorpay account: it is marked test
// and not counted. Every answer is kept, so an order is looked up once.
const realMoney = new Map<string, boolean>();

async function checkOrders(orders: { providerOrderId: string; createdAt: Date }[]) {
  const unknown = orders.filter((o) => !realMoney.has(o.providerOrderId));
  if (!unknown.length) return;
  const live = new Set<string>();
  let complete = razorpayMode() !== "live"; // with a test key no order is real money
  if (!complete) {
    const from = Math.floor(Math.min(...unknown.map((o) => o.createdAt.getTime())) / 1000) - 60;
    for (let page = 0; page < MAX_PAGES && !complete; page++) {
      const { items } = await listPayments({ from, count: PAGE_SIZE, skip: page * PAGE_SIZE });
      for (const p of items) if (p.order_id) live.add(p.order_id);
      complete = items.length < PAGE_SIZE;
    }
  }
  for (const o of unknown) {
    if (live.has(o.providerOrderId)) realMoney.set(o.providerOrderId, true);
    // Razorpay's list can be a little late, so a fresh order stays undecided and counts as real.
    else if (complete && (razorpayMode() !== "live" || o.createdAt.getTime() < Date.now() - HOUR_MS)) realMoney.set(o.providerOrderId, false);
  }
}

// Everyone who paid for diamonds, by Razorpay or Google Play, the latest payment first, and the totals. Money in rupees.
// Payments that did not reach our account are marked test and never counted. Refunds are not in these orders.
export async function listBuyers(_req: Request, res: Response) {
  const now = Date.now();
  const today = Math.floor((now + IST_OFFSET_MS) / DAY_MS) * DAY_MS - IST_OFFSET_MS;
  const month = new Date(now + IST_OFFSET_MS);
  const monthStart = Date.UTC(month.getUTCFullYear(), month.getUTCMonth(), 1) - IST_OFFSET_MS;

  const orders = await PaymentOrder.find({ status: "paid" }).sort({ paidAt: -1 }).lean();
  try {
    await checkOrders(orders.filter((o) => o.provider === "razorpay"));
  } catch (err) {
    console.error("Razorpay did not answer for the buyers list", err);
    throw new HttpError(502, "Razorpay did not answer"); // no total is better than a wrong one
  }
  const byUser = new Map<string, Event[]>();
  for (const o of orders) {
    const events = byUser.get(String(o.userId)) ?? [];
    events.push({
      type: "PACK",
      at: o.paidAt ?? o.createdAt,
      product: `${o.diamonds} diamonds`,
      amount: o.amountPaise / 100,
      currency: o.currency,
      via: o.provider === "razorpay" ? "Razorpay" : "Google Play",
      order: o.providerPaymentId,
      // Google Play orders without real money are saved with amount 0.
      test: o.provider === "razorpay" ? realMoney.get(o.providerOrderId) === false : o.amountPaise === 0,
    });
    byUser.set(String(o.userId), events);
  }

  const totals = { people: 0, again: 0, today: 0, week: 0, earned: {} as Money, earnedMonth: {} as Money };
  for (const all of byUser.values()) {
    const events = all.filter((e) => !e.test);
    if (!events.length) continue;
    const first = events[events.length - 1].at.getTime();
    totals.people += 1;
    if (events.length > 1) totals.again += 1;
    if (first >= today) totals.today += 1;
    if (first >= today - 6 * DAY_MS) totals.week += 1;
    for (const e of events) {
      add(totals.earned, e);
      if (e.at.getTime() >= monthStart) add(totals.earnedMonth, e);
    }
  }

  const shown = [...byUser].slice(0, MAX_BUYERS);
  const users = await User.find({ _id: { $in: shown.map(([id]) => id) } }).select("name").lean();
  const names = new Map(users.map((u) => [String(u._id), u.name]));
  const rows = shown.map(([id, events]) => {
    const real = events.filter((e) => !e.test);
    const shownEvents = real.length ? real : events;
    const paid: Money = {};
    real.forEach((e) => add(paid, e));
    return {
      id,
      code: id.slice(-6).toUpperCase(),
      name: names.get(id) ?? "Deleted account",
      status: "paid",
      product: shownEvents[0].product,
      startedAt: shownEvents[shownEvents.length - 1].at,
      test: !real.length,
      paid,
      events,
    };
  });
  res.json({ connected: true, totals, rows });
}
