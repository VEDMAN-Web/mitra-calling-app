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
  listReconCombined,
  fetchRazorpayXBalance,
  RazorpayPaymentDetail,
  RazorpayReconRow,
} from "../../common/utils/razorpay";

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;
const PAGE_SIZE = 100; // Razorpay's maximum per call
const MAX_SCAN_PAGES = 30; // at most 3000 account payments are scanned per request
const RECON_PAGE_SIZE = 1000; // Razorpay's maximum for the reconciliation report
const MAX_RECON_PAGES = 5;
const SETTLEMENT_MONTHS = 3; // settlements are rebuilt for this month and the 2 before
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

// The Razorpay account can hold payments from other apps. Only payments whose order we created are Crush Call's.
// Razorpay cannot filter by app, so this pages through the account and keeps our payments. Scanning stops once
// `max` payments are found, when the account runs out, or at MAX_SCAN_PAGES.
async function ourPayments(opts: { from?: number; to?: number; max?: number }) {
  const items: RazorpayPaymentDetail[] = [];
  const orders = new Map<string, OrderInfo>();
  let skip = 0;
  let pages = 0;
  let exhausted = false;
  while (pages < MAX_SCAN_PAGES) {
    const page = await listPayments({ from: opts.from, to: opts.to, count: PAGE_SIZE, skip });
    pages++;
    skip += PAGE_SIZE;
    const found = await orderInfoByRazorpayOrderId(page.items.map((p) => p.order_id ?? ""));
    for (const [id, info] of found) orders.set(id, info);
    items.push(...page.items.filter((p) => p.order_id && found.has(p.order_id)));
    if (page.items.length < PAGE_SIZE) {
      exhausted = true;
      break;
    }
    if (opts.max !== undefined && items.length >= opts.max) break;
  }
  const enough = opts.max !== undefined && items.length >= opts.max;
  return { items, orders, truncated: !exhausted && !enough };
}

async function paymentsSection() {
  const todayStart = startOfTodayIstSeconds();
  const [todayScan, recentScan] = await Promise.all([
    ourPayments({ from: todayStart }),
    ourPayments({ max: 100 }),
  ]);

  const today = todayScan.items;
  const paid = today.filter((p) => p.status === "captured" || p.status === "refunded");
  const failed = today.filter((p) => p.status === "failed");
  const refunded = today.filter((p) => (p.amount_refunded ?? 0) > 0);
  const sum = (list: RazorpayPaymentDetail[], pick: (p: RazorpayPaymentDetail) => number) =>
    list.reduce((total, p) => total + pick(p), 0);

  const recent = recentScan.items.slice(0, 20);
  const recentFailed = recentScan.items.filter((p) => p.status === "failed").slice(0, 10);

  return {
    today: {
      paid: { count: paid.length, amountPaise: sum(paid, (p) => p.amount) },
      failed: { count: failed.length, amountPaise: sum(failed, (p) => p.amount) },
      refunded: { count: refunded.length, amountPaise: sum(refunded, (p) => p.amount_refunded ?? 0) },
      feesPaise: sum(paid, (p) => p.fee ?? 0),
      truncated: todayScan.truncated,
    },
    recent: recent.map((p) => toPaymentView(p, recentScan.orders)),
    recentFailed: recentFailed.map((p) => toPaymentView(p, recentScan.orders)),
  };
}

// All reconciliation lines settled in one month (Razorpay returns at most 1000 per call).
async function reconRowsForMonth(year: number, month: number): Promise<RazorpayReconRow[]> {
  const rows: RazorpayReconRow[] = [];
  for (let page = 0; page < MAX_RECON_PAGES; page++) {
    const result = await listReconCombined({ year, month, count: RECON_PAGE_SIZE, skip: page * RECON_PAGE_SIZE });
    rows.push(...result.items);
    if (result.items.length < RECON_PAGE_SIZE) break;
  }
  return rows;
}

// Razorpay settles the whole account in one transfer, so the account's settlement list mixes other apps in.
// Crush Call's share of each settlement is rebuilt from the reconciliation report, keeping only our payments.
async function settlementsSection() {
  const istNow = new Date(Date.now() + IST_OFFSET_MS);
  const months = Array.from({ length: SETTLEMENT_MONTHS }, (_, i) => {
    const d = new Date(Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth() - i, 1));
    return { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, startSeconds: Math.floor(d.getTime() / 1000) };
  });
  const rows = (await Promise.all(months.map((m) => reconRowsForMonth(m.year, m.month)))).flat();
  const settled = rows.filter((r) => r.settlement_id);

  const orderIds = settled.map((r) => r.order_id ?? "").filter(Boolean);
  const paymentIds = settled.flatMap((r) => [r.payment_id ?? "", r.entity_id ?? ""]).filter(Boolean);
  const mine = await PaymentOrder.find({
    $or: [{ providerOrderId: { $in: orderIds } }, { providerPaymentId: { $in: paymentIds } }],
  }).select("providerOrderId providerPaymentId");
  const ourOrderIds = new Set(mine.map((o) => o.providerOrderId));
  const ourPaymentIds = new Set(mine.map((o) => o.providerPaymentId).filter(Boolean) as string[]);

  const bySettlement = new Map<string, { amountPaise: number; feesPaise: number; taxPaise: number }>();
  for (const r of settled) {
    const isOurs =
      (r.order_id && ourOrderIds.has(r.order_id)) ||
      (r.payment_id && ourPaymentIds.has(r.payment_id)) ||
      (r.entity_id && ourPaymentIds.has(r.entity_id));
    if (!isOurs) continue;
    const total = bySettlement.get(r.settlement_id as string) ?? { amountPaise: 0, feesPaise: 0, taxPaise: 0 };
    total.amountPaise += (r.credit ?? 0) - (r.debit ?? 0);
    total.feesPaise += r.fee ?? 0;
    total.taxPaise += r.tax ?? 0;
    bySettlement.set(r.settlement_id as string, total);
  }
  if (!bySettlement.size) return { items: [] };

  const oldest = Math.min(...months.map((m) => m.startSeconds));
  const meta = new Map((await listSettlements({ from: oldest, count: PAGE_SIZE })).items.map((s) => [s.id, s]));

  const items = [...bySettlement.entries()]
    .map(([id, total]) => {
      const s = meta.get(id);
      const at = s?.created_at ?? settled.find((r) => r.settlement_id === id)?.settled_at ?? 0;
      return {
        id,
        ...total,
        status: s?.status ?? "processed",
        utr: s?.utr ?? settled.find((r) => r.settlement_id === id)?.settlement_utr ?? null,
        createdAt: new Date(at * 1000).toISOString(),
      };
    })
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
    .slice(0, 5);
  return { items };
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
    // Only Crush Call's payments are listed, so the whole filtered list is built once (and cached) and then paged here.
    const scan = await cached(`payments:${from}:${to}`, () => ourPayments({ from, to }));
    const matching = status ? scan.items.filter((p) => p.status === status) : scan.items;
    const start = (page - 1) * limit;
    res.json({
      configured: true,
      mode: razorpayMode(),
      page,
      limit,
      hasMore: start + limit < matching.length,
      truncated: scan.truncated,
      items: matching.slice(start, start + limit).map((p) => toPaymentView(p, scan.orders)),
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
