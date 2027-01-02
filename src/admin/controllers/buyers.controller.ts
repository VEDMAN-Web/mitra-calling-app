import { Request, Response } from "express";
import { PaymentOrder } from "../../models/PaymentOrder";
import { User } from "../../models/User";

const DAY_MS = 24 * 60 * 60 * 1000;
const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const MAX_BUYERS = 2000;

type Event = { type: "PACK"; at: Date; product: string; amount: number; currency: string; via: string; order?: string };
type Money = Record<string, number>;

const add = (sums: Money, e: Event) => {
  sums[e.currency] = Math.round(((sums[e.currency] ?? 0) + e.amount) * 100) / 100;
};

// Everyone who paid for diamonds, by Razorpay or Google Play, the latest payment first, and the totals. Money in rupees.
// Read from our own orders, so it also works when Razorpay does not answer. Refunds are not in these orders.
export async function listBuyers(_req: Request, res: Response) {
  const now = Date.now();
  const today = Math.floor((now + IST_OFFSET_MS) / DAY_MS) * DAY_MS - IST_OFFSET_MS;
  const month = new Date(now + IST_OFFSET_MS);
  const monthStart = Date.UTC(month.getUTCFullYear(), month.getUTCMonth(), 1) - IST_OFFSET_MS;

  const orders = await PaymentOrder.find({ status: "paid" }).sort({ paidAt: -1 }).lean();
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
    });
    byUser.set(String(o.userId), events);
  }

  const totals = { people: byUser.size, again: 0, today: 0, week: 0, earned: {} as Money, earnedMonth: {} as Money };
  for (const events of byUser.values()) {
    const first = events[events.length - 1].at.getTime();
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
    const paid: Money = {};
    events.forEach((e) => add(paid, e));
    return {
      id,
      code: id.slice(-6).toUpperCase(),
      name: names.get(id) ?? "Deleted account",
      status: "paid",
      product: events[0].product,
      startedAt: events[events.length - 1].at,
      paid,
      events,
    };
  });
  res.json({ connected: true, totals, rows });
}
