import { Request, Response } from "express";
import { Types } from "mongoose";
import { WithdrawalRequest, WithdrawalStatus } from "../../models/WithdrawalRequest";
import { Partner } from "../../models/Partner";
import { dispatchRazorpayXPayout, markWithdrawalPaid, rejectWithdrawal, revealWithdrawalPayTo } from "../../shared/services/wallet.service";
import { getPayoutSettings, updatePayoutSettings } from "../../shared/services/payoutSettings.service";
import { HttpError } from "../../common/utils/HttpError";

const WITHDRAWAL_STATUSES: WithdrawalStatus[] = ["requested", "processing", "paid", "rejected"];

export async function listWithdrawalRequests(req: Request, res: Response) {
  const status = req.query.status as WithdrawalStatus | undefined;
  if (status !== undefined && !WITHDRAWAL_STATUSES.includes(status)) {
    throw new HttpError(400, `status must be one of ${WITHDRAWAL_STATUSES.join(", ")}`);
  }
  const filter = status ? { status } : {};

  const requests = await WithdrawalRequest.find(filter).sort({ requestedAt: -1 });
  const partnerIds = [...new Set(requests.map((r) => String(r.partnerId)))];
  const partners = await Partner.find({ _id: { $in: partnerIds } }).select("name partnerCode");
  const partnerById = new Map(partners.map((p) => [String(p._id), p]));

  res.json({
    requests: requests.map((r) => {
      const partner = partnerById.get(String(r.partnerId));
      return {
        id: String(r._id),
        partner: { id: String(r.partnerId), name: partner?.name ?? null, partnerCode: partner?.partnerCode ?? null },
        amountPaise: r.amountPaise,
        payTo: r.payToMasked,
        status: r.status,
        payoutMode: r.payoutMode ?? "manual",
        razorpayPayoutId: r.razorpayPayoutId ?? null,
        failureReason: r.failureReason ?? null,
        utr: r.utr ?? null,
        rejectReason: r.rejectReason ?? null,
        requestedAt: r.requestedAt,
        processedAt: r.processedAt ?? null,
      };
    }),
  });
}

export async function revealPayTo(req: Request, res: Response) {
  res.json(await revealWithdrawalPayTo(req.actor!.id, String(req.params.id)));
}

export async function markPaid(req: Request, res: Response) {
  const { utr } = req.body as { utr?: string };
  const request = await markWithdrawalPaid(req.actor!.id, String(req.params.id), utr ?? "");
  res.json({ id: String(request._id), status: request.status, utr: request.utr });
}

export async function payViaRazorpayX(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid withdrawal id");

  const request = await dispatchRazorpayXPayout(id, req.actor!.id);
  res.json({
    id: String(request._id),
    status: request.status,
    payoutMode: request.payoutMode,
    razorpayPayoutId: request.razorpayPayoutId ?? null,
    utr: request.utr ?? null,
  });
}

export async function reject(req: Request, res: Response) {
  const { reason } = req.body as { reason?: string };
  if (!reason?.trim()) throw new HttpError(400, "reason is required");

  const request = await rejectWithdrawal(req.actor!.id, String(req.params.id), reason.trim());
  res.json({ id: String(request._id), status: request.status, rejectReason: request.rejectReason });
}

export async function getAdminPayoutSettings(_req: Request, res: Response) {
  res.json({ payoutSettings: await getPayoutSettings() });
}

export async function updateAdminPayoutSettings(req: Request, res: Response) {
  const { autoPayoutEnabled } = req.body as { autoPayoutEnabled?: unknown };
  if (typeof autoPayoutEnabled !== "boolean") {
    throw new HttpError(400, "autoPayoutEnabled must be a boolean");
  }

  res.json({ payoutSettings: await updatePayoutSettings(req.actor!.id, autoPayoutEnabled) });
}
