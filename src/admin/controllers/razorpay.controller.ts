import { Request, Response } from "express";
import { Types } from "mongoose";
import { PaymentOrder } from "../../models/PaymentOrder";
import { WithdrawalRequest, WithdrawalStatus } from "../../models/WithdrawalRequest";
import { HttpError } from "../../common/utils/HttpError";
import {
  razorpayConfigured,
  razorpayXConfigured,
  razorpayMode,
  listPayments,
  listSettlements,
  fetchRazorpayXBalance,
  RazorpayPaymentDetail,
} from "../../common/utils/razorpay";

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;
const PAGE_SIZE = 100; // Razorpay's maximum per call
const MAX_TODAY_PAGES = 5; // at most 500 payments are scanned for "today"
const CACHE_TTL_MS = 60 * 1000;
const WITHDRAWAL_STATUSES: WithdrawalStatus[] = ["requested", "processing", "paid", "rejected"];
const PAYMENT_STATUSES = ["created", "authorized", "captured", "refunded", "failed"];

// Razorpay is slow and rate limited, so every admin screen load must not hit it. Results are kept for a minute.
const cache = new Map<string, { at: number; value: unknown }>();

async function cached<T>(key: string, load: () => Promise<T>): Promise<T> {
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return hit.value as T;
  const value = await load();
  cache.set(key, { at: Date.now(), value });
  return value;
}

function errorMessage(err: unknown): string {
  return err instanceof Error ? err.message : "Unknown error";
}

// Runs one part of the screen on its own so a Razorpay failure shows as an error card, not a broken page.
async function section<T>(load: () => Promise<T>): Promise<({ ok: true } & T) | { ok: false; error: string }> {
  try {
    return { ok: true, ...(await load()) };
  } catch (err) {
    return { ok: false, error: errorMessage(err) };
  }
}

function startOfTodayIstSeconds(): number {
  const istMs = Date.now() + IST_OFFSET_MS;
  return Math.floor((istMs - (istMs % DAY_MS) - IST_OFFSET_MS) / 1000);
}

type OrderInfo = { userId: string; userName: string | null; diamonds: number };

async function orderInfoByRazorpayOrderId(orderIds: string[]): Promise<Map<string, OrderInfo>> {
  const ids = [...new Set(orderIds.filter(Boolean))];
  const map = new Map<string, OrderInfo>();
  if (!ids.length) return map;
  const orders = await PaymentOrder.find({ providerOrderId: { $in: ids } })
    .select("providerOrderId userId diamonds")
    .populate("userId", "name");
  for (const o of orders) {
    const user = o.userId as unknown as { _id: Types.ObjectId; name?: string } | null;
    map.set(o.providerOrderId, {
      userId: String(user?._id ?? ""),
      userName: user?.name ?? null,
      diamonds: o.diamonds,
    });
  }
  return map;
}

function methodDetail(p: RazorpayPaymentDetail): string | null {
  if (p.vpa) return p.vpa;
  if (p.card?.last4) return `${p.card.network ?? "Card"} ••••${p.card.last4}`;
  if (p.bank) return p.bank;
  if (p.wallet) return p.wallet;
  return null;
}

function toPaymentView(p: RazorpayPaymentDetail, orders: Map<string, OrderInfo>) {
  const order = p.order_id ? orders.get(p.order_id) : undefined;
  return {
    id: p.id,
    orderId: p.order_id ?? null,
    amountPaise: p.amount,
    status: p.status,
    method: p.method ?? null,
    methodDetail: methodDetail(p),
    feePaise: p.fee ?? null,
    taxPaise: p.tax ?? null,
    amountRefundedPaise: p.amount_refunded ?? 0,
    refundStatus: p.refund_status ?? null,
    errorCode: p.error_code ?? null,
    errorDescription: p.error_description ?? null,
    createdAt: new Date(p.created_at * 1000).toISOString(),
    user: order ? { id: order.userId, name: order.userName } : null,
    diamonds: order?.diamonds ?? null,
  };
}

async function paymentsSection() {
  const todayStart = startOfTodayIstSeconds();

  // First page is also the "recent" list. Keep paging only while every payment is still from today.
  let skip = 0;
  let pages = 0;
  const all: RazorpayPaymentDetail[] = [];
  let reachedOlder = false;
  let more = true;
  while (more && pages < MAX_TODAY_PAGES) {
    const page = await listPayments({ count: PAGE_SIZE, skip });
    pages++;
    skip += PAGE_SIZE;
    all.push(...page.items);
    reachedOlder = page.items.some((p) => p.created_at < todayStart);
    more = page.items.length === PAGE_SIZE && !reachedOlder;
  }
  const truncated = more && !reachedOlder;

  const today = all.filter((p) => p.created_at >= todayStart);
  const paid = today.filter((p) => p.status === "captured" || p.status === "refunded");
  const failed = today.filter((p) => p.status === "failed");
  const refunded = today.filter((p) => (p.amount_refunded ?? 0) > 0);
  const sum = (list: RazorpayPaymentDetail[], pick: (p: RazorpayPaymentDetail) => number) =>
    list.reduce((total, p) => total + pick(p), 0);

  const recent = all.slice(0, 20);
  const recentFailed = all.filter((p) => p.status === "failed").slice(0, 10);
  const orders = await orderInfoByRazorpayOrderId([...recent, ...recentFailed].map((p) => p.order_id ?? ""));

  return {
    today: {
      paid: { count: paid.length, amountPaise: sum(paid, (p) => p.amount) },
      failed: { count: failed.length, amountPaise: sum(failed, (p) => p.amount) },
      refunded: { count: refunded.length, amountPaise: sum(refunded, (p) => p.amount_refunded ?? 0) },
      feesPaise: sum(paid, (p) => p.fee ?? 0),
      truncated,
    },
    recent: recent.map((p) => toPaymentView(p, orders)),
    recentFailed: recentFailed.map((p) => toPaymentView(p, orders)),
  };
}

async function settlementsSection() {
  const result = await listSettlements({ count: 5 });
  return {
    items: result.items.map((s) => ({
      id: s.id,
      amountPaise: s.amount,
      feesPaise: s.fees,
      taxPaise: s.tax,
      status: s.status,
      utr: s.utr ?? null,
      createdAt: new Date(s.created_at * 1000).toISOString(),
    })),
  };
}

// Partner withdrawals come from our own database, so this part works without RazorpayX.
async function payoutsSection() {
  const [grouped, recent] = await Promise.all([
    WithdrawalRequest.aggregate<{ _id: WithdrawalStatus; count: number; amountPaise: number }>([
      { $group: { _id: "$status", count: { $sum: 1 }, amountPaise: { $sum: "$amountPaise" } } },
    ]),
    WithdrawalRequest.find().sort({ requestedAt: -1 }).limit(10).populate("partnerId", "name"),
  ]);

  const counts = Object.fromEntries(
    WITHDRAWAL_STATUSES.map((status) => {
      const row = grouped.find((g) => g._id === status);
      return [status, { count: row?.count ?? 0, amountPaise: row?.amountPaise ?? 0 }];
    })
  );

  return {
    counts,
    recent: recent.map((w) => {
      const partner = w.partnerId as unknown as { _id: Types.ObjectId; name?: string } | null;
      return {
        id: String(w._id),
        partner: partner ? { id: String(partner._id), name: partner.name ?? null } : null,
        amountPaise: w.amountPaise,
        status: w.status,
        payoutMode: w.payoutMode,
        payTo: w.payToMasked?.maskedTo ?? null,
        utr: w.utr ?? null,
        failureReason: w.failureReason ?? null,
        rejectReason: w.rejectReason ?? null,
        requestedAt: w.requestedAt,
        processedAt: w.processedAt ?? null,
      };
    }),
  };
}

async function razorpayXSection() {
  if (!razorpayXConfigured()) return { configured: false as const };
  const accountNumber = process.env.RAZORPAYX_ACCOUNT_NUMBER as string;
  try {
    const balance = await fetchRazorpayXBalance(accountNumber);
    return { configured: true as const, ok: true as const, balancePaise: balance.balance };
  } catch (err) {
    return { configured: true as const, ok: false as const, error: errorMessage(err) };
  }
}

export async function getRazorpayOverview(_req: Request, res: Response) {
  const generatedAt = new Date();
  const payouts = await section(payoutsSection);

  if (!razorpayConfigured()) {
    res.json({ configured: false, mode: null, generatedAt, payouts });
    return;
  }

  const [payments, settlements, razorpayX] = await Promise.all([
    cached("overview:payments", () => section(paymentsSection)),
    cached("overview:settlements", () => section(settlementsSection)),
    cached("overview:razorpayx", razorpayXSection),
  ]);

  res.json({
    configured: true,
    mode: razorpayMode(),
    generatedAt,
    payments,
    settlements,
    payouts,
    razorpayX,
  });
}

function parseDateParam(name: string, value: unknown): number | undefined {
  if (value === undefined || value === "") return undefined;
  const ms = new Date(String(value)).getTime();
  if (Number.isNaN(ms)) throw new HttpError(400, `${name} must be a valid date`);
  return Math.floor(ms / 1000);
}

export async function listRazorpayPayments(req: Request, res: Response) {
  const limit = Math.min(PAGE_SIZE, Math.max(1, Number(req.query.limit) || 25));
  const page = Math.max(1, Number(req.query.page) || 1);
  const status = req.query.status === undefined || req.query.status === "" ? undefined : String(req.query.status);
  if (status !== undefined && !PAYMENT_STATUSES.includes(status)) {
    throw new HttpError(400, `status must be one of ${PAYMENT_STATUSES.join(", ")}`);
  }
  const from = parseDateParam("from", req.query.from);
  const to = parseDateParam("to", req.query.to);

  if (!razorpayConfigured()) {
    res.json({ configured: false, mode: null, page, limit, items: [], hasMore: false });
    return;
  }

  try {
    const result = await cached(`payments:${from}:${to}:${page}:${limit}`, () =>
      listPayments({ from, to, count: limit, skip: (page - 1) * limit })
    );
    // Razorpay cannot filter by status, so the filter is applied to this page only.
    const items = status ? result.items.filter((p) => p.status === status) : result.items;
    const orders = await orderInfoByRazorpayOrderId(items.map((p) => p.order_id ?? ""));
    res.json({
      configured: true,
      mode: razorpayMode(),
      page,
      limit,
      hasMore: result.items.length === limit,
      items: items.map((p) => toPaymentView(p, orders)),
    });
  } catch (err) {
    res.json({
      configured: true,
      mode: razorpayMode(),
      page,
      limit,
      items: [],
      hasMore: false,
      error: errorMessage(err),
    });
  }
}
