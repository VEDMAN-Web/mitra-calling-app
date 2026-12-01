import { Request, Response } from "express";
import { WithdrawalRequest, WithdrawalStatus } from "../../models/WithdrawalRequest";
import { Partner } from "../../models/Partner";
import { markWithdrawalPaid, rejectWithdrawal } from "../../shared/services/wallet.service";
import { HttpError } from "../../common/utils/HttpError";

export async function listWithdrawalRequests(req: Request, res: Response) {
  const status = req.query.status as WithdrawalStatus | undefined;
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
        utr: r.utr ?? null,
        rejectReason: r.rejectReason ?? null,
        requestedAt: r.requestedAt,
        processedAt: r.processedAt ?? null,
      };
    }),
  });
}

export async function markPaid(req: Request, res: Response) {
  const { utr } = req.body as { utr?: string };
  const request = await markWithdrawalPaid(req.actor!.id, String(req.params.id), utr ?? "");
  res.json({ id: String(request._id), status: request.status, utr: request.utr });
}

export async function reject(req: Request, res: Response) {
  const { reason } = req.body as { reason?: string };
  if (!reason?.trim()) throw new HttpError(400, "reason is required");

  const request = await rejectWithdrawal(req.actor!.id, String(req.params.id), reason.trim());
  res.json({ id: String(request._id), status: request.status, rejectReason: request.rejectReason });
}
