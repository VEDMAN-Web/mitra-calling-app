import { blockedPartnerIdsOf } from "./block.service";
import { Types } from "mongoose";
import { Transaction, ITransaction, TransactionType } from "../../models/Transaction";
import { User } from "../../models/User";
import { Partner, IPartner } from "../../models/Partner";
import { CallLog, ICallLog } from "../../models/CallLog";
import { DiamondPackage, IDiamondPackage } from "../../models/DiamondPackage";
import { GIFTS, Gift } from "../../config/gifts";
import { toAbsoluteMediaUrl } from "../../config/upload";
import { HttpError } from "../../common/utils/HttpError";

const VALID_TYPES = new Set<TransactionType>(["purchase", "call_deduction", "signup_bonus", "gift_sent"]);
const GIFTS_BY_ID = new Map<string, Gift>(GIFTS.map((g) => [g.id, g]));
const PARTNER_SELECT = "name age bio avatarUrl assets languages isOnline";

export interface WalletPartnerDetail {
  id: string;
  name: string;
  isBlocked?: boolean;
  age?: number;
  bio?: string;
  avatarUrl?: string;
  assets?: string[];
  languages: string[];
  isOnline: boolean;
}

export interface WalletCallDetail {
  id: string;
  status: ICallLog["status"];
  initiatedBy: ICallLog["initiatedBy"];
  durationSeconds: number;
  totalDiamondsCharged: number;
}

export interface WalletPackageDetail {
  id: string;
  label: string;
  diamonds: number;
  priceInr: number;
}

export interface WalletPaymentDetail {
  provider: string;
  orderId?: string;
  paymentId?: string;
  amountInr?: number;
}

export interface WalletHistoryItem {
  id: string;
  type: TransactionType;
  amount: number;
  direction: "credit" | "debit";
  balanceAfter: number;
  label: string;
  createdAt: Date;
  partner?: WalletPartnerDetail;
  gift?: Gift;
  call?: WalletCallDetail;
  package?: WalletPackageDetail;
  payment?: WalletPaymentDetail;
}

export interface WalletSummaryTotals {
  totalCredited: number;
  totalSpent: number;
  totalPurchased: number;
  totalCallSpent: number;
  totalGiftSpent: number;
}

export interface UserWalletHistoryResult {
  diamondBalance: number;
  page: number;
  limit: number;
  total: number;
  hasMore: boolean;
  summary: WalletSummaryTotals;
  transactions: WalletHistoryItem[];
}

function parseTypeFilter(raw?: string): TransactionType[] | null {
  if (!raw || !raw.trim() || raw.trim().toLowerCase() === "all") return null;
  const parts = raw
    .split(",")
    .map((p) => p.trim())
    .filter(Boolean);
  if (parts.length === 0) return null;

  const invalid = parts.filter((p) => !VALID_TYPES.has(p as TransactionType));
  if (invalid.length > 0) {
    throw new HttpError(
      400,
      `Invalid transaction type: ${invalid.join(", ")}. Allowed: purchase, call_deduction, gift_sent, signup_bonus`
    );
  }
  return Array.from(new Set(parts)) as TransactionType[];
}

function objectIdString(val: unknown): string | null {
  if (!val) return null;
  const str = String(val).trim();
  return Types.ObjectId.isValid(str) ? str : null;
}

function formatPartner(partner: IPartner): WalletPartnerDetail {
  const assets = partner.assets?.map((a) => toAbsoluteMediaUrl(a)).filter((u): u is string => Boolean(u));
  return {
    id: String(partner._id),
    name: partner.name,
    ...(partner.age !== undefined && { age: partner.age }),
    ...(partner.bio && { bio: partner.bio }),
    ...(partner.avatarUrl && { avatarUrl: toAbsoluteMediaUrl(partner.avatarUrl) }),
    ...(assets && assets.length > 0 && { assets }),
    languages: partner.languages ?? [],
    isOnline: partner.isOnline,
  };
}

// Calls are billed per chunk, one transaction each. Numbers every chunk of the given calls so the
// rows of one call can be told apart. Reads whole calls, since a call may span two history pages.
async function buildCallMinuteLabels(userId: Types.ObjectId, callIds: string[]): Promise<Map<string, string>> {
  const labels = new Map<string, string>();
  if (callIds.length === 0) return labels;

  const chunks = await Transaction.find({
    userId,
    type: "call_deduction",
    "meta.callId": { $in: callIds.map((id) => new Types.ObjectId(id)) },
  })
    .sort({ createdAt: 1, _id: 1 })
    .select("meta");

  const billedSeconds = new Map<string, number>();
  for (const chunk of chunks) {
    const meta = (chunk.meta ?? {}) as Record<string, unknown>;
    const callId = String(meta.callId);
    const seconds = Number(meta.chunkSeconds) || 60;
    const start = billedSeconds.get(callId) ?? 0;
    const minute = `Minute ${Math.floor(start / 60) + 1}`;
    labels.set(String(chunk._id), seconds < 60 ? `${minute} (${(start % 60) / seconds + 1}/${60 / seconds})` : minute);
    billedSeconds.set(callId, start + seconds);
  }
  return labels;
}

function buildLabel(
  tx: ITransaction,
  partner?: WalletPartnerDetail,
  gift?: Gift,
  pkg?: WalletPackageDetail
): string {
  switch (tx.type) {
    case "purchase":
      return pkg ? `Purchased ${pkg.label}` : `Purchased ${tx.amount} diamonds`;
    case "gift_sent": {
      const giftName = gift?.label ?? "Gift";
      return partner ? `Sent ${giftName} to ${partner.name}` : `Sent ${giftName}`;
    }
    case "call_deduction":
      return partner ? `Video call with ${partner.name}` : "Video call";
    case "signup_bonus":
      return "Signup bonus";
    default:
      return tx.type;
  }
}

function buildPaymentDetail(
  tx: ITransaction,
  meta: Record<string, unknown>,
  pkg?: WalletPackageDetail
): WalletPaymentDetail | undefined {
  if (tx.type !== "purchase") return undefined;
  const provider = typeof meta.provider === "string" && meta.provider ? meta.provider : "demo";
  const orderId = typeof meta.orderId === "string" && meta.orderId ? meta.orderId : undefined;
  const paymentId = typeof meta.paymentId === "string" && meta.paymentId ? meta.paymentId : undefined;

  let amountInr: number | undefined;
  if (typeof meta.amountPaise === "number" && Number.isFinite(meta.amountPaise)) {
    amountInr = Math.round(meta.amountPaise) / 100;
  } else if (typeof meta.priceInr === "number" && Number.isFinite(meta.priceInr)) {
    amountInr = meta.priceInr;
  } else if (pkg) {
    amountInr = pkg.priceInr;
  }

  return {
    provider,
    ...(orderId && { orderId }),
    ...(paymentId && { paymentId }),
    ...(amountInr !== undefined && { amountInr }),
  };
}

async function computeSummary(userId: Types.ObjectId): Promise<WalletSummaryTotals> {
  const rows = await Transaction.aggregate<{ _id: TransactionType; total: number }>([
    { $match: { userId } },
    { $group: { _id: "$type", total: { $sum: "$amount" } } },
  ]);

  const byType = new Map<TransactionType, number>(rows.map((r) => [r._id, r.total]));
  const totalPurchased = byType.get("purchase") ?? 0;
  const signupBonus = byType.get("signup_bonus") ?? 0;
  const totalCallSpent = Math.abs(byType.get("call_deduction") ?? 0);
  const totalGiftSpent = Math.abs(byType.get("gift_sent") ?? 0);

  return {
    totalCredited: totalPurchased + Math.max(0, signupBonus),
    totalSpent: totalCallSpent + totalGiftSpent,
    totalPurchased,
    totalCallSpent,
    totalGiftSpent,
  };
}

/**
 * Returns the authenticated user's full diamond wallet history (purchases, gifts sent,
 * call deductions, signup bonus) enriched with partner profile details, gift info,
 * call summary, and package/payment info without redundant internal fields.
 */
export async function getUserWalletHistory(
  userId: string,
  options: { page?: number; limit?: number; type?: string } = {}
): Promise<UserWalletHistoryResult> {
  if (!Types.ObjectId.isValid(userId)) throw new HttpError(400, "Invalid user id");

  const page = Math.max(1, Math.floor(options.page ?? 1));
  const limit = Math.min(100, Math.max(1, Math.floor(options.limit ?? 20)));
  const types = parseTypeFilter(options.type);

  const userObjectId = new Types.ObjectId(userId);
  const filter: Record<string, unknown> = {
    userId: userObjectId,
    // Hide zero-diamond rows such as signup/login bonuses when the bonus is configured as 0.
    amount: { $ne: 0 },
  };
  if (types) filter.type = { $in: types };

  const [user, transactions, total, summary] = await Promise.all([
    User.findById(userObjectId).select("diamondBalance"),
    Transaction.find(filter)
      .sort({ createdAt: -1, _id: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
    Transaction.countDocuments(filter),
    computeSummary(userObjectId),
  ]);

  if (!user) throw new HttpError(404, "User not found");

  const partnerIds = new Set<string>();
  const callIds = new Set<string>();
  const packageIds = new Set<string>();
  const packageSlugs = new Set<string>();

  for (const tx of transactions) {
    const meta = (tx.meta ?? {}) as Record<string, unknown>;
    const partnerId = objectIdString(meta.partnerId);
    if (partnerId) partnerIds.add(partnerId);

    const callId = objectIdString(meta.callId);
    if (callId) callIds.add(callId);

    const packageId = objectIdString(meta.packageId);
    if (packageId) {
      packageIds.add(packageId);
    } else if (typeof meta.packageId === "string" && meta.packageId.trim()) {
      packageSlugs.add(meta.packageId.trim());
    }
  }

  const packageOr: Record<string, unknown>[] = [];
  if (packageIds.size > 0) packageOr.push({ _id: { $in: Array.from(packageIds) } });
  if (packageSlugs.size > 0) packageOr.push({ id: { $in: Array.from(packageSlugs) } });

  const [partners, calls, packages] = await Promise.all([
    partnerIds.size > 0
      ? Partner.find({ _id: { $in: Array.from(partnerIds) } }).select(PARTNER_SELECT)
      : Promise.resolve([] as IPartner[]),
    callIds.size > 0
      ? CallLog.find({ _id: { $in: Array.from(callIds) } }).select(
          "partnerId status initiatedBy durationSeconds diamondsCharged"
        )
      : Promise.resolve([] as ICallLog[]),
    packageOr.length > 0
      ? DiamondPackage.find({ $or: packageOr }).select("id label diamonds priceInr")
      : Promise.resolve([] as IDiamondPackage[]),
  ]);

  // If a call_deduction record somehow omitted meta.partnerId, recover it from CallLog.
  const callsMap = new Map<string, ICallLog>(calls.map((c) => [String(c._id), c]));
  const missingPartnerIds = new Set<string>();
  for (const c of calls) {
    const pid = String(c.partnerId);
    if (!partnerIds.has(pid)) missingPartnerIds.add(pid);
  }
  if (missingPartnerIds.size > 0) {
    const extraPartners = await Partner.find({ _id: { $in: Array.from(missingPartnerIds) } }).select(PARTNER_SELECT);
    partners.push(...extraPartners);
  }

  const partnersMap = new Map<string, WalletPartnerDetail>(
    partners.map((p) => [String(p._id), formatPartner(p)])
  );
  const packagesMap = new Map<string, WalletPackageDetail>();
  for (const p of packages) {
    const detail: WalletPackageDetail = {
      id: String(p._id),
      label: p.label,
      diamonds: p.diamonds,
      priceInr: p.priceInr,
    };
    packagesMap.set(String(p._id), detail);
    packagesMap.set(p.id, detail);
  }

  const minuteLabels = await buildCallMinuteLabels(userObjectId, Array.from(callIds));

  const blockedIds = new Set((await blockedPartnerIdsOf(userId)).map(String));

  const items: WalletHistoryItem[] = transactions.map((tx) => {
    const meta = (tx.meta ?? {}) as Record<string, unknown>;
    const callId = objectIdString(meta.callId);
    const callDoc = callId ? callsMap.get(callId) : undefined;

    const partnerId = objectIdString(meta.partnerId) ?? (callDoc ? String(callDoc.partnerId) : null);
    const partner = partnerId ? partnersMap.get(partnerId) : undefined;

    const giftId = typeof meta.giftId === "string" ? meta.giftId : null;
    const gift = tx.type === "gift_sent" && giftId ? GIFTS_BY_ID.get(giftId) : undefined;

    const packageKey =
      objectIdString(meta.packageId) ??
      (typeof meta.packageId === "string" && meta.packageId.trim() ? meta.packageId.trim() : null);
    const pkg = tx.type === "purchase" && packageKey ? packagesMap.get(packageKey) : undefined;

    const call: WalletCallDetail | undefined = callDoc
      ? {
          id: String(callDoc._id),
          status: callDoc.status,
          initiatedBy: callDoc.initiatedBy,
          durationSeconds: callDoc.durationSeconds ?? 0,
          totalDiamondsCharged: callDoc.diamondsCharged,
        }
      : undefined;

    const payment = buildPaymentDetail(tx, meta, pkg);

    return {
      id: String(tx._id),
      type: tx.type,
      amount: tx.amount,
      direction: tx.amount >= 0 ? "credit" : "debit",
      balanceAfter: tx.balanceAfter,
      label: [buildLabel(tx, partner, gift, pkg), minuteLabels.get(String(tx._id))].filter(Boolean).join(" · "),
      createdAt: tx.createdAt,
      ...(partner && { partner: { ...partner, isBlocked: blockedIds.has(partner.id) } }),
      ...(gift && { gift }),
      ...(call && { call }),
      ...(pkg && { package: pkg }),
      ...(payment && { payment }),
    };
  });

  return {
    diamondBalance: user.diamondBalance,
    page,
    limit,
    total,
    hasMore: page * limit < total,
    summary,
    transactions: items,
  };
}
