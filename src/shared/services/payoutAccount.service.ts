import { PayoutAccount, IPayoutAccount, PayoutMethod } from "../../models/PayoutAccount";
import { encrypt, decrypt, maskLast4 } from "../../common/utils/encryption";
import { HttpError } from "../../common/utils/HttpError";
import { notifyPartner } from "./notification.service";
import { logAdminAction } from "./wallet.service";

export interface PayoutAccountInput {
  method: PayoutMethod;
  upiId?: string;
  accountHolder?: string;
  accountNumber?: string;
  ifsc?: string;
  pan?: string;
}

function validate(input: PayoutAccountInput): void {
  if (input.method === "upi") {
    if (!input.upiId?.trim()) throw new HttpError(400, "upiId is required for UPI payout");
  } else if (input.method === "bank") {
    if (!input.accountHolder?.trim()) throw new HttpError(400, "accountHolder is required for bank payout");
    if (!input.accountNumber?.trim()) throw new HttpError(400, "accountNumber is required for bank payout");
    if (!input.ifsc?.trim()) throw new HttpError(400, "ifsc is required for bank payout");
  } else {
    throw new HttpError(400, "method must be upi or bank");
  }
}

export function maskedPayoutAccountView(account: IPayoutAccount) {
  return {
    method: account.method,
    maskedTo:
      account.method === "upi" ? maskLast4(account.upiId ?? "") : maskLast4(account.accountNumberLast4 ?? ""),
    accountHolder: account.accountHolder,
    ifsc: account.ifsc,
    hasPan: Boolean(account.panEnc),
    // Records saved before verification moved to the withdrawal request are still "pending".
    status: account.status === "pending" ? "approved" : account.status,
    rejectReason: account.rejectReason ?? null,
  };
}

// Saved details can be used at once: admin checks them on each withdrawal request.
export async function upsertPayoutAccount(partnerId: string, input: PayoutAccountInput): Promise<IPayoutAccount> {
  validate(input);

  const update: Partial<IPayoutAccount> & Record<string, unknown> = {
    method: input.method,
    status: "approved",
    rejectReason: undefined,
    approvedBy: undefined,
    approvedAt: undefined,
  };

  if (input.method === "upi") {
    update.upiId = input.upiId!.trim();
    update.accountHolder = undefined;
    update.accountNumberEnc = undefined;
    update.accountNumberLast4 = undefined;
    update.ifsc = undefined;
  } else {
    const accountNumber = input.accountNumber!.trim();
    update.upiId = undefined;
    update.accountHolder = input.accountHolder!.trim();
    update.accountNumberEnc = encrypt(accountNumber);
    update.accountNumberLast4 = accountNumber.slice(-4);
    update.ifsc = input.ifsc!.trim().toUpperCase();
  }

  if (input.pan?.trim()) {
    const pan = input.pan.trim().toUpperCase();
    update.panEnc = encrypt(pan);
    update.panLast4 = pan.slice(-4);
  }

  return PayoutAccount.findOneAndUpdate({ partnerId }, { $set: update }, { new: true, upsert: true });
}

export async function approvePayoutAccount(adminId: string, partnerId: string): Promise<IPayoutAccount> {
  const account = await PayoutAccount.findOne({ partnerId });
  if (!account) throw new HttpError(404, "Payout account not found");

  account.status = "approved";
  account.rejectReason = undefined;
  account.approvedBy = adminId;
  account.approvedAt = new Date();
  await account.save();

  await logAdminAction(adminId, "payout_account_approve", "payout_account", String(account._id));
  await notifyPartner(partnerId, "payout_account_approved", "Payout details approved", "You can now withdraw money.");

  return account;
}

export async function rejectPayoutAccount(adminId: string, partnerId: string, reason: string): Promise<IPayoutAccount> {
  const account = await PayoutAccount.findOne({ partnerId });
  if (!account) throw new HttpError(404, "Payout account not found");

  account.status = "rejected";
  account.rejectReason = reason || "Not specified";
  await account.save();

  await logAdminAction(adminId, "payout_account_reject", "payout_account", String(account._id), {
    meta: { reason: account.rejectReason },
  });
  await notifyPartner(
    partnerId,
    "payout_account_rejected",
    "Payout details not approved",
    account.rejectReason,
    { reason: account.rejectReason }
  );

  return account;
}

export async function revealPayoutAccount(adminId: string, partnerId: string) {
  const account = await PayoutAccount.findOne({ partnerId });
  if (!account) throw new HttpError(404, "Payout account not found");

  await logAdminAction(adminId, "payout_account_reveal", "payout_account", String(account._id));

  return {
    method: account.method,
    upiId: account.upiId ?? null,
    accountHolder: account.accountHolder ?? null,
    accountNumber: account.accountNumberEnc ? decrypt(account.accountNumberEnc) : null,
    ifsc: account.ifsc ?? null,
    pan: account.panEnc ? decrypt(account.panEnc) : null,
  };
}
