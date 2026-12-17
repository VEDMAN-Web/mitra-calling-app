import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { PayoutAccount } from "../../models/PayoutAccount";
import { maskedPayoutAccountView, approvePayoutAccount, rejectPayoutAccount, revealPayoutAccount } from "../../shared/services/payoutAccount.service";
import { adjustBalance, getWalletSummary, listWalletTransactions } from "../../shared/services/wallet.service";
import { HttpError } from "../../common/utils/HttpError";

function partnerIdOf(req: Request): string {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid partner id");
  return id;
}

export async function getPayoutAccount(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  const account = await PayoutAccount.findOne({ partnerId });
  if (!account) return res.json({ account: null });
  res.json({ account: maskedPayoutAccountView(account) });
}

export async function revealPayoutAccountDetails(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  const revealed = await revealPayoutAccount(req.actor!.id, partnerId);
  res.json(revealed);
}

export async function approve(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  const account = await approvePayoutAccount(req.actor!.id, partnerId);
  res.json({ account: maskedPayoutAccountView(account) });
}

export async function reject(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  const { reason } = req.body as { reason?: string };
  if (!reason?.trim()) throw new HttpError(400, "reason is required");

  const account = await rejectPayoutAccount(req.actor!.id, partnerId, reason.trim());
  res.json({ account: maskedPayoutAccountView(account) });
}

export async function getPartnerWallet(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  if (!(await Partner.exists({ _id: partnerId }))) throw new HttpError(404, "Partner not found");

  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const [wallet, transactions] = await Promise.all([
    getWalletSummary(partnerId),
    listWalletTransactions(partnerId, page, limit),
  ]);

  res.json({ wallet, page, limit, transactions });
}

export async function postAdjustment(req: Request, res: Response) {
  const partnerId = partnerIdOf(req);
  const { amountPaise, reason } = req.body as { amountPaise?: number; reason?: string };
  if (typeof amountPaise !== "number") throw new HttpError(400, "amountPaise is required");
  if (!reason?.trim()) throw new HttpError(400, "reason is required");

  await adjustBalance(req.actor!.id, partnerId, amountPaise, reason.trim());
  res.status(201).json({ success: true });
}
