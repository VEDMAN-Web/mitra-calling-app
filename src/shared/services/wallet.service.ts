import mongoose, { Types } from "mongoose";
import { PartnerTransaction, IPartnerTransaction, PartnerTransactionType } from "../../models/PartnerTransaction";
import { PayoutAccount } from "../../models/PayoutAccount";
import { WithdrawalRequest, IWithdrawalRequest } from "../../models/WithdrawalRequest";
import { AdminActivityLog, AdminActivityAction } from "../../models/AdminActivityLog";
import { Attendance } from "../../models/Attendance";
import { GIFTS } from "../../config/gifts";
import { MIN_ONLINE_SECONDS_FOR_FIXED_PAY, MIN_WITHDRAWAL_PAISE } from "../../config/wallet";
import { PARTNER_FIXED_DAILY_PAY } from "../../config/gifts";
import { istDateString, nextIstDayStart } from "../../common/utils/istDay";
import { bonusInrOf } from "../../common/utils/giftBonus";
import { encrypt, decrypt, maskLast4 } from "../../common/utils/encryption";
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
  targetType: "withdrawal" | "payout_account" | "partner",
  targetId: string,
  extra: { amountPaise?: number; meta?: Record<string, unknown> } = {}
): Promise<void> {
  await AdminActivityLog.create({ adminId, action, targetType, targetId, ...extra });
}

export interface WalletSummary {
  availablePaise: number;
  pendingPaise: number;
  earnedTodayPaise: number;
  canWithdraw: boolean;
  whyNot: string | null;
}

export async function getWalletSummary(partnerId: string): Promise<WalletSummary> {
  const now = new Date();
  const today = istDateString(now);

  const transactions = await PartnerTransaction.find({ partnerId }).select(
    "type amountPaise amountInr amountDiamonds availableAt createdAt"
  );

  let availablePaise = 0;
  let earnedTodayPaise = 0;
  const earningTypes: PartnerTransactionType[] = ["gift_bonus", "fixed_pay", "call_pay"];
  for (const tx of transactions) {
    const paise = signedPaiseOf(tx);
    if (isAvailable(tx, now)) availablePaise += paise;
    else if (earningTypes.includes(tx.type) && istDateString(tx.createdAt) === today) earnedTodayPaise += paise;
  }

  const pendingRequest = await WithdrawalRequest.findOne({ partnerId, status: "requested" }).select("amountPaise");
  const pendingPaise = pendingRequest?.amountPaise ?? 0;

  const payoutAccount = await PayoutAccount.findOne({ partnerId }).select("status");

  let whyNot: string | null = null;
  if (!payoutAccount || payoutAccount.status !== "approved") whyNot = "Your payout details are not approved yet";
  else if (pendingRequest) whyNot = "You already have a withdrawal request waiting";
  else if (availablePaise < MIN_WITHDRAWAL_PAISE) whyNot = `Minimum withdrawal is ₹${MIN_WITHDRAWAL_PAISE / 100}`;

  return { availablePaise, pendingPaise, earnedTodayPaise, canWithdraw: !whyNot, whyNot };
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
  try {
    let request: IWithdrawalRequest | undefined;
    await session.withTransaction(async () => {
      const payoutAccount = await PayoutAccount.findOne({ partnerId }).session(session);
      if (!payoutAccount || payoutAccount.status !== "approved") {
        throw new HttpError(400, "Your payout details are not approved yet");
      }

      const existing = await WithdrawalRequest.findOne({ partnerId, status: "requested" }).session(session);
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
    return request;
  } finally {
    await session.endSession();
  }
}

export async function markWithdrawalPaid(adminId: string, requestId: string, utr: string): Promise<IWithdrawalRequest> {
  if (!utr || !utr.trim()) throw new HttpError(400, "utr is required");

  const request = await WithdrawalRequest.findOneAndUpdate(
    { _id: requestId, status: "requested" },
    { $set: { status: "paid", utr: utr.trim(), processedAt: new Date(), processedBy: adminId } },
    { new: true }
  );
  if (!request) {
    if (!(await WithdrawalRequest.exists({ _id: requestId }))) throw new HttpError(404, "Withdrawal request not found");
    throw new HttpError(409, "This request has already been processed");
  }

  await logAdminAction(adminId, "withdrawal_mark_paid", "withdrawal", String(request._id), {
    amountPaise: request.amountPaise,
    meta: { utr: request.utr },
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

export async function rejectWithdrawal(adminId: string, requestId: string, reason: string): Promise<IWithdrawalRequest> {
  const session = await mongoose.startSession();
  let request: IWithdrawalRequest | undefined;
  try {
    await session.withTransaction(async () => {
      const rejectReason = reason || "Not specified";
      const found = await WithdrawalRequest.findOneAndUpdate(
        { _id: requestId, status: "requested" },
        { $set: { status: "rejected", rejectReason, processedAt: new Date(), processedBy: adminId } },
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

  await logAdminAction(adminId, "withdrawal_reject", "withdrawal", String(request._id), {
    amountPaise: request.amountPaise,
    meta: { reason: request.rejectReason },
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
