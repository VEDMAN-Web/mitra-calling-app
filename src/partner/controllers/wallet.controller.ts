import { Request, Response } from "express";
import { PayoutAccount } from "../../models/PayoutAccount";
import { WithdrawalRequest } from "../../models/WithdrawalRequest";
import {
  getWalletSummary,
  listWalletTransactions,
  createWithdrawal,
} from "../../shared/services/wallet.service";
import { maskedPayoutAccountView, upsertPayoutAccount, PayoutAccountInput } from "../../shared/services/payoutAccount.service";
import { HttpError } from "../../common/utils/HttpError";

export async function getWallet(req: Request, res: Response) {
  const summary = await getWalletSummary(req.actor!.id);
  res.json(summary);
}

export async function getWalletTransactions(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const transactions = await listWalletTransactions(req.actor!.id, page, limit);
  res.json({ page, limit, transactions });
}

export async function getPayoutAccount(req: Request, res: Response) {
  const account = await PayoutAccount.findOne({ partnerId: req.actor!.id });
  if (!account) return res.json({ account: null });
  res.json({ account: maskedPayoutAccountView(account) });
}

export async function putPayoutAccount(req: Request, res: Response) {
  const { method, upiId, accountHolder, accountNumber, ifsc, pan } = req.body as PayoutAccountInput;
  const account = await upsertPayoutAccount(req.actor!.id, { method, upiId, accountHolder, accountNumber, ifsc, pan });
  res.json({ account: maskedPayoutAccountView(account) });
}

export async function postWithdrawal(req: Request, res: Response) {
  const { amountPaise } = req.body as { amountPaise?: number };
  if (typeof amountPaise !== "number") throw new HttpError(400, "amountPaise is required");

  const request = await createWithdrawal(req.actor!.id, amountPaise);
  res.status(201).json({
    id: String(request._id),
    amountPaise: request.amountPaise,
    status: request.status,
    payoutMode: request.payoutMode ?? "manual",
    payTo: request.payToMasked,
    requestedAt: request.requestedAt,
  });
}

export async function listWithdrawals(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);

  const requests = await WithdrawalRequest.find({ partnerId: req.actor!.id })
    .sort({ requestedAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  res.json({
    page,
    limit,
    requests: requests.map((r) => ({
      id: String(r._id),
      amountPaise: r.amountPaise,
      status: r.status,
      payoutMode: r.payoutMode ?? "manual",
      payTo: r.payToMasked,
      utr: r.utr ?? null,
      rejectReason: r.rejectReason ?? null,
      requestedAt: r.requestedAt,
      processedAt: r.processedAt ?? null,
    })),
  });
}
