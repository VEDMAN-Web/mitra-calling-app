import mongoose, { Types } from "mongoose";
import { PartnerTransaction, IPartnerTransaction, PartnerTransactionType } from "../../models/PartnerTransaction";
import { PayoutAccount } from "../../models/PayoutAccount";
import { Partner } from "../../models/Partner";
import { WithdrawalRequest, IWithdrawalRequest } from "../../models/WithdrawalRequest";
import { AdminActivityLog, AdminActivityAction } from "../../models/AdminActivityLog";
import { Attendance } from "../../models/Attendance";
import { GIFTS } from "../../config/gifts";
import { MIN_ONLINE_SECONDS_FOR_FIXED_PAY, MIN_WITHDRAWAL_PAISE } from "../../config/wallet";
import { PARTNER_FIXED_DAILY_PAY } from "../../config/gifts";
import { istDateString, nextIstDayStart } from "../../common/utils/istDay";
import { bonusInrOf } from "../../common/utils/giftBonus";
import { encrypt, decrypt, maskLast4 } from "../../common/utils/encryption";
import { createContact, createFundAccount, createPayout, razorpayXConfigured } from "../../common/utils/razorpay";
import { HttpError } from "../../common/utils/HttpError";
import { notifyPartner } from "./notification.service";

// Signed paise for one ledger line. New lines always carry amountPaise already signed correctly
// per type; only legacy gift_bonus records (written before this field existed) fall back to the
// rupee amount.
export function signedPaiseOf(tx: Pick<IPartnerTransaction, "type" | "amountPaise" | "amountInr" | "amountDiamonds">): number {
  if (typeof tx.amountPaise === "number") return tx.amountPaise;
  if (tx.type === "gift_bonus") return Math.round(bonusInrOf(tx as { amountInr?: number; amountDiamonds: number }) * 100);
  return 0;
}

function isAvailable(tx: { availableAt?: Date | null }, now: Date): boolean {
  return !tx.availableAt || tx.availableAt <= now;
}

async function logAdminAction(
  adminId: string,
  action: AdminActivityAction,
  targetType: "withdrawal" | "payout_account" | "partner" | "payout_settings",
  targetId: string,
  extra: { amountPaise?: number; meta?: Record<string, unknown> } = {}
): Promise<void> {
  await AdminActivityLog.create({ adminId, action, targetType, targetId, ...extra });
}

export interface PartnerWalletTotals {
  availablePaise: number;
  pendingPaise: number;
  earnedTodayPaise: number;
}

export interface WalletSummary extends PartnerWalletTotals {
  canWithdraw: boolean;
  whyNot: string | null;
}

export async function getWalletTotalsMap(partnerIds: string[]): Promise<Map<string, PartnerWalletTotals>> {
  const result = new Map<string, PartnerWalletTotals>();
  if (partnerIds.length === 0) return result;

  const now = new Date();
  const today = istDateString(now);
  const earningTypes: PartnerTransactionType[] = ["gift_bonus", "fixed_pay", "call_pay"];

  const [transactions, pendingRequests] = await Promise.all([
    PartnerTransaction.find({ partnerId: { $in: partnerIds } }).select(
      "partnerId type amountPaise amountInr amountDiamonds availableAt createdAt"
    ),
    WithdrawalRequest.find({
      partnerId: { $in: partnerIds },
      status: { $in: ["requested", "processing"] },
    }).select("partnerId amountPaise"),
  ]);

  for (const id of partnerIds) {
    result.set(id, { availablePaise: 0, pendingPaise: 0, earnedTodayPaise: 0 });
  }

  for (const tx of transactions) {
    const entry = result.get(String(tx.partnerId));
    if (!entry) continue;
    const paise = signedPaiseOf(tx);
    if (isAvailable(tx, now)) entry.availablePaise += paise;
    else if (earningTypes.includes(tx.type) && istDateString(tx.createdAt) === today) entry.earnedTodayPaise += paise;
  }

  for (const req of pendingRequests) {
    const entry = result.get(String(req.partnerId));
    if (entry) entry.pendingPaise += req.amountPaise;
  }

  return result;
}

export async function getWalletSummary(partnerId: string): Promise<WalletSummary> {
  const totals = (await getWalletTotalsMap([partnerId])).get(partnerId) ?? {
    availablePaise: 0,
    pendingPaise: 0,
    earnedTodayPaise: 0,
  };

  const payoutAccount = await PayoutAccount.findOne({ partnerId }).select("status");

  let whyNot: string | null = null;
  if (!payoutAccount) whyNot = "Add your payout details first";
  else if (payoutAccount.status === "rejected") whyNot = "Your payout details were rejected, please update them";
  else if (totals.pendingPaise > 0) whyNot = "You already have a withdrawal request waiting";
  else if (totals.availablePaise < MIN_WITHDRAWAL_PAISE) whyNot = `Minimum withdrawal is ₹${MIN_WITHDRAWAL_PAISE / 100}`;

  return { ...totals, canWithdraw: !whyNot, whyNot };
}

function giftTransactionLabel(tx: IPartnerTransaction): string {
  const meta = (tx.meta ?? {}) as { giftId?: string; giftLabel?: string; userName?: string };
  const gift = GIFTS.find((g) => g.id === meta.giftId);
  const label = meta.giftLabel ?? gift?.label ?? "Gift";
  return meta.userName ? `${label} from ${meta.userName}` : label;
}

function transactionLabel(tx: IPartnerTransaction): string {
  switch (tx.type) {
    case "gift_bonus":
      return giftTransactionLabel(tx);
    case "fixed_pay":
      return "Daily pay";
    case "call_pay":
      return "Call pay";
    case "withdrawal":
      return "Withdrawal";
    case "withdrawal_reversal":
      return "Withdrawal reversed";
    case "adjustment": {
      const reason = (tx.meta as { reason?: string } | undefined)?.reason;
      return reason ? `Adjustment: ${reason}` : "Adjustment";
    }
    default:
      return tx.type;
  }
}

export async function listWalletTransactions(partnerId: string, page: number, limit: number) {
  const transactions = await PartnerTransaction.find({ partnerId })
    .sort({ createdAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  return transactions.map((tx) => ({
    id: String(tx._id),
    type: tx.type,
    amountPaise: signedPaiseOf(tx),
    label: transactionLabel(tx),
    createdAt: tx.createdAt,
  }));
}

// Atomically credits the day's fixed pay the first time she crosses the minimum online time.
// Safe to call repeatedly (from the heartbeat and from goOffline): a second call is a no-op.
export async function awardFixedPayIfEligible(partnerId: string, date: string, onlineSeconds: number): Promise<void> {
  if (onlineSeconds < MIN_ONLINE_SECONDS_FOR_FIXED_PAY) return;

  const awarded = await Attendance.findOneAndUpdate(
    { partnerId, date, fixedPayAwarded: false },
    { $set: { fixedPayAwarded: true, fixedPayAmount: PARTNER_FIXED_DAILY_PAY } }
  );
  if (!awarded) return;

  await PartnerTransaction.create({
    partnerId,
    type: "fixed_pay",
    amountPaise: PARTNER_FIXED_DAILY_PAY * 100,
    availableAt: nextIstDayStart(),
    meta: { date },
  });
}

function maskedPayTo(account: {
  method: "upi" | "bank";
  upiId?: string;
  accountNumberLast4?: string;
}): { method: "upi" | "bank"; maskedTo: string } {
  if (account.method === "upi") return { method: "upi", maskedTo: `UPI ${maskLast4(account.upiId ?? "")}` };
  return { method: "bank", maskedTo: `Bank ${maskLast4(account.accountNumberLast4 ?? "")}` };
}

export async function createWithdrawal(partnerId: string, amountPaise: number): Promise<IWithdrawalRequest> {
  if (!Number.isInteger(amountPaise) || amountPaise < MIN_WITHDRAWAL_PAISE) {
    throw new HttpError(400, `amountPaise must be a whole number of at least ${MIN_WITHDRAWAL_PAISE}`);
  }

  const session = await mongoose.startSession();
  let request: IWithdrawalRequest | undefined;
  try {
    await session.withTransaction(async () => {
      const payoutAccount = await PayoutAccount.findOne({ partnerId }).session(session);
      if (!payoutAccount) throw new HttpError(400, "Add your payout details first");
      if (payoutAccount.status === "rejected") {
        throw new HttpError(400, "Your payout details were rejected, please update them");
      }

      const existing = await WithdrawalRequest.findOne({
        partnerId,
        status: { $in: ["requested", "processing"] },
      }).session(session);
      if (existing) throw new HttpError(409, "You already have a withdrawal request waiting");

      const { availablePaise } = await getWalletSummary(partnerId);
      if (amountPaise > availablePaise) throw new HttpError(400, "Amount is more than your available balance");

      const payToPlain = {
        method: payoutAccount.method,
        upiId: payoutAccount.upiId,
        accountHolder: payoutAccount.accountHolder,
        accountNumber: payoutAccount.accountNumberEnc ? decrypt(payoutAccount.accountNumberEnc) : undefined,
        ifsc: payoutAccount.ifsc,
        pan: payoutAccount.panEnc ? decrypt(payoutAccount.panEnc) : undefined,
      };

      const [created] = await WithdrawalRequest.create(
        [
          {
            partnerId,
            amountPaise,
            payToEnc: encrypt(JSON.stringify(payToPlain)),
            payToMasked: maskedPayTo(payoutAccount),
            status: "requested",
            // No auto payout: an admin looks at every request and pays it by hand or through RazorpayX.
            payoutMode: "manual",
          },
        ],
        { session }
      );

      const [ledgerTx] = await PartnerTransaction.create(
        [
          {
            partnerId,
            type: "withdrawal",
            amountPaise: -amountPaise,
            availableAt: new Date(),
            meta: { withdrawalRequestId: String(created._id) },
          },
        ],
        { session }
      );

      created.ledgerTxId = ledgerTx._id as Types.ObjectId;
      await created.save({ session });
      request = created;
    });
    if (!request) throw new HttpError(500, "Withdrawal transaction did not complete");
  } finally {
    await session.endSession();
  }

  return request;
}

// The details saved with the request, which is where the money must go. Her account may have changed since.
export async function revealWithdrawalPayTo(adminId: string, requestId: string) {
  if (!Types.ObjectId.isValid(requestId)) throw new HttpError(400, "Invalid withdrawal id");
  const request = await WithdrawalRequest.findById(requestId);
  if (!request) throw new HttpError(404, "Withdrawal request not found");

  await logAdminAction(adminId, "payout_account_reveal", "withdrawal", String(request._id));

  const payTo = JSON.parse(decrypt(request.payToEnc)) as Record<string, string | undefined>;
  return {
    method: payTo.method,
    upiId: payTo.upiId ?? null,
    accountHolder: payTo.accountHolder ?? null,
    accountNumber: payTo.accountNumber ?? null,
    ifsc: payTo.ifsc ?? null,
    pan: payTo.pan ?? null,
  };
}

export async function finalizePaidWithdrawal(
  requestId: string,
  utr: string,
  processedBy: string,
  allowedStatuses: ("requested" | "processing")[] = ["requested", "processing"]
): Promise<IWithdrawalRequest> {
  const request = await WithdrawalRequest.findOneAndUpdate(
    { _id: requestId, status: { $in: allowedStatuses } },
    { $set: { status: "paid", utr: utr.trim(), processedAt: new Date(), processedBy } },
    { new: true }
  );
  if (!request) {
    if (!(await WithdrawalRequest.exists({ _id: requestId }))) throw new HttpError(404, "Withdrawal request not found");
    throw new HttpError(409, "This request has already been processed");
  }

  await logAdminAction(processedBy, "withdrawal_mark_paid", "withdrawal", String(request._id), {
    amountPaise: request.amountPaise,
    meta: { utr: request.utr, payoutMode: request.payoutMode },
  });

  await notifyPartner(
    String(request.partnerId),
    "withdrawal_paid",
    "Payment sent",
    `₹${(request.amountPaise / 100).toFixed(2)} has been sent to your account.`,
    { withdrawalRequestId: String(request._id), utr: request.utr }
  );

  return request;
}

export async function markWithdrawalPaid(adminId: string, requestId: string, utr: string): Promise<IWithdrawalRequest> {
  if (!utr || !utr.trim()) throw new HttpError(400, "utr is required");
  return finalizePaidWithdrawal(requestId, utr, adminId, ["requested"]);
}

export async function finalizeRejectedWithdrawal(
  requestId: string,
  reason: string,
  processedBy: string,
  allowedStatuses: ("requested" | "processing")[] = ["requested", "processing"]
): Promise<IWithdrawalRequest> {
  const session = await mongoose.startSession();
  let request: IWithdrawalRequest | undefined;
  try {
    await session.withTransaction(async () => {
      const rejectReason = reason || "Not specified";
      const found = await WithdrawalRequest.findOneAndUpdate(
        { _id: requestId, status: { $in: allowedStatuses } },
        { $set: { status: "rejected", rejectReason, processedAt: new Date(), processedBy } },
        { new: true, session }
      );
      if (!found) {
        if (!(await WithdrawalRequest.exists({ _id: requestId }).session(session))) {
          throw new HttpError(404, "Withdrawal request not found");
        }
        throw new HttpError(409, "This request has already been processed");
      }

      await PartnerTransaction.create(
        [
          {
            partnerId: found.partnerId,
            type: "withdrawal_reversal",
            amountPaise: found.amountPaise,
            availableAt: new Date(),
            meta: { withdrawalRequestId: String(found._id), reason: found.rejectReason },
          },
        ],
        { session }
      );

      request = found;
    });
  } finally {
    await session.endSession();
  }
  if (!request) throw new HttpError(500, "Reject transaction did not complete");

  await logAdminAction(processedBy, "withdrawal_reject", "withdrawal", String(request._id), {
    amountPaise: request.amountPaise,
    meta: { reason: request.rejectReason, payoutMode: request.payoutMode },
  });

  await notifyPartner(
    String(request.partnerId),
    "withdrawal_rejected",
    "Withdrawal rejected",
    `Your withdrawal was rejected: ${request.rejectReason}`,
    { withdrawalRequestId: String(request._id), reason: request.rejectReason }
  );

  return request;
}

export async function rejectWithdrawal(adminId: string, requestId: string, reason: string): Promise<IWithdrawalRequest> {
  return finalizeRejectedWithdrawal(requestId, reason, adminId, ["requested"]);
}

export async function dispatchRazorpayXPayout(requestId: string, actorId: string): Promise<IWithdrawalRequest> {
  if (!razorpayXConfigured()) {
    throw new HttpError(
      503,
      "RazorpayX is not configured (RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET, and RAZORPAYX_ACCOUNT_NUMBER are required)"
    );
  }

  const claimed = await WithdrawalRequest.findOneAndUpdate(
    { _id: requestId, status: "requested" },
    { $set: { status: "processing", payoutMode: "razorpayx", failureReason: undefined } },
    { new: true }
  );
  if (!claimed) {
    if (!(await WithdrawalRequest.exists({ _id: requestId }))) throw new HttpError(404, "Withdrawal request not found");
    throw new HttpError(409, "This request has already been processed");
  }

  const payTo = JSON.parse(decrypt(claimed.payToEnc)) as {
    method: "upi" | "bank";
    upiId?: string;
    accountHolder?: string;
    accountNumber?: string;
    ifsc?: string;
  };
  const partner = await Partner.findById(claimed.partnerId).select("name email phone");

  try {
    const contact = await createContact({
      name: payTo.accountHolder || partner?.name || "Mitra Partner",
      email: partner?.email,
      contact: partner?.phone,
      referenceId: String(claimed.partnerId),
    });
    const fundAccount = await createFundAccount({
      contactId: contact.id,
      method: payTo.method,
      upiId: payTo.upiId,
      accountHolder: payTo.accountHolder,
      accountNumber: payTo.accountNumber,
      ifsc: payTo.ifsc,
    });
    const payout = await createPayout({
      fundAccountId: fundAccount.id,
      amountPaise: claimed.amountPaise,
      mode: payTo.method === "upi" ? "UPI" : "IMPS",
      referenceId: String(claimed._id),
      idempotencyKey: String(claimed._id),
    });

    await WithdrawalRequest.updateOne(
      { _id: claimed._id },
      {
        $set: {
          razorpayContactId: contact.id,
          razorpayFundAccountId: fundAccount.id,
          razorpayPayoutId: payout.id,
        },
      }
    );

    await logAdminAction(actorId, "withdrawal_auto_payout", "withdrawal", String(claimed._id), {
      amountPaise: claimed.amountPaise,
      meta: { razorpayPayoutId: payout.id, status: payout.status },
    });

    if (payout.status === "processed") {
      return finalizePaidWithdrawal(String(claimed._id), payout.utr || payout.id, actorId, ["processing"]);
    }
    if (payout.status === "rejected" || payout.status === "failed" || payout.status === "cancelled") {
      return finalizeRejectedWithdrawal(
        String(claimed._id),
        payout.failure_reason || `RazorpayX payout ${payout.status}`,
        actorId,
        ["processing"]
      );
    }

    return (await WithdrawalRequest.findById(claimed._id)) ?? claimed;
  } catch (err) {
    const errMsg = err instanceof Error ? err.message : "RazorpayX payout failed";
    await WithdrawalRequest.updateOne(
      { _id: claimed._id, status: "processing" },
      { $set: { status: "requested", failureReason: errMsg } }
    );
    throw new HttpError(502, errMsg);
  }
}

export async function adjustBalance(
  adminId: string,
  partnerId: string,
  amountPaise: number,
  reason: string
): Promise<void> {
  if (!Number.isInteger(amountPaise) || amountPaise === 0) throw new HttpError(400, "amountPaise must be a non-zero whole number");
  if (!reason || !reason.trim()) throw new HttpError(400, "reason is required");

  await PartnerTransaction.create({
    partnerId,
    type: "adjustment",
    amountPaise,
    availableAt: new Date(),
    meta: { reason: reason.trim(), adminId },
  });

  await logAdminAction(adminId, "balance_adjustment", "partner", partnerId, { amountPaise, meta: { reason: reason.trim() } });
}

export { logAdminAction };
