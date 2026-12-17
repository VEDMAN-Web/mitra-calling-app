import { Request, Response } from "express";
import { Types } from "mongoose";
import { Partner } from "../../models/Partner";
import { Attendance } from "../../models/Attendance";
import { CallLog } from "../../models/CallLog";
import { PartnerTransaction, IPartnerTransaction } from "../../models/PartnerTransaction";
import { User } from "../../models/User";
import { GIFTS } from "../../config/gifts";
import { istDateString, istDayRange } from "../../common/utils/istDay";
import { BONUS_INR_EXPRESSION, bonusInrOf, giftValueDiamondsOf, roundInr } from "../../common/utils/giftBonus";
import { onlineSecondsToday } from "../../shared/services/presence.service";
import { getWalletSummary } from "../../shared/services/wallet.service";
import { HttpError } from "../../common/utils/HttpError";

export async function getDashboard(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const today = istDateString();
  const startOfDay = istDayRange(today).start;

  const attendance = await Attendance.findOne({ partnerId, date: today });
  const giftBonusAgg = await PartnerTransaction.aggregate([

    { $match: { partnerId: new Types.ObjectId(partnerId), type: "gift_bonus", createdAt: { $gte: startOfDay } } },
    { $group: { _id: null, total: { $sum: BONUS_INR_EXPRESSION } } },
  ]);
  const callsToday = await CallLog.find({
    partnerId,
    status: "completed",
    isCloudVideo: { $ne: true },
    requestedAt: { $gte: startOfDay },
  }).select("durationSeconds");

  const callsCompleted = callsToday.length;
  const totalTalkSeconds = callsToday.reduce((sum, c) => sum + (c.durationSeconds || 0), 0);
  const avgCallDurationSeconds = callsCompleted ? Math.round(totalTalkSeconds / callsCompleted) : 0;
  const fixedPayToday = attendance?.fixedPayAmount ?? 0;
  const giftBonusToday = roundInr(giftBonusAgg[0]?.total ?? 0);

  res.json({
    isOnline: (await Partner.findById(partnerId).select("isOnline"))?.isOnline ?? false,
    fixedPayToday,
    giftBonusToday,
    totalPayoutToday: roundInr(fixedPayToday + giftBonusToday),
    callsCompleted,
    totalTalkSeconds,
    avgCallDurationSeconds,
    onlineSecondsToday: await onlineSecondsToday(partnerId),
  });
}

export async function getPayoutSummary(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const date = typeof req.query.date === "string" ? req.query.date : istDateString();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new HttpError(400, "date must be YYYY-MM-DD");
  const { start: startOfDay, end: endOfDay } = istDayRange(date);

  const attendance = await Attendance.findOne({ partnerId, date });
  const giftBonusAgg = await PartnerTransaction.aggregate([
    {
      $match: {
        partnerId: new Types.ObjectId(partnerId),
        type: "gift_bonus",
        createdAt: { $gte: startOfDay, $lte: endOfDay },
      },
    },
    { $group: { _id: null, total: { $sum: BONUS_INR_EXPRESSION } } },
  ]);
  const calls = await CallLog.find({
    partnerId,
    status: "completed",
    isCloudVideo: { $ne: true },
    requestedAt: { $gte: startOfDay, $lte: endOfDay },
  }).select("durationSeconds");

  const callsCompleted = calls.length;
  const totalTalkSeconds = calls.reduce((sum, c) => sum + (c.durationSeconds || 0), 0);
  const avgCallDurationSeconds = callsCompleted ? Math.round(totalTalkSeconds / callsCompleted) : 0;
  const fixedPay = attendance?.fixedPayAmount ?? 0;
  const giftBonus = roundInr(giftBonusAgg[0]?.total ?? 0);
  const wallet = await getWalletSummary(partnerId);

  res.json({
    date,
    fixedPay,
    giftBonus,
    totalPayout: roundInr(fixedPay + giftBonus),
    callsCompleted,
    totalTalkSeconds,
    avgCallDurationSeconds,
    availablePaise: wallet.availablePaise,
    pendingPaise: wallet.pendingPaise,
  });
}

type GiftMeta = {
  giftId?: string;
  userId?: string;
  userName?: string;
  giftLabel?: string;
  giftEmoji?: string;
  giftValueDiamonds?: number;
};

function giftMetaOf(tx: IPartnerTransaction): GiftMeta {
  return (tx.meta ?? {}) as GiftMeta;
}

// Records made before the gift fields were stored get label, emoji, value and sender name filled in here.
function toGiftHistoryItem(tx: IPartnerTransaction, nameById: Map<string, string>) {
  const meta = giftMetaOf(tx);
  const gift = GIFTS.find((g) => g.id === meta.giftId);
  const fromId = meta.userId ?? null;
  return {
    id: String(tx._id),
    giftId: meta.giftId ?? null,
    label: meta.giftLabel ?? gift?.label ?? null,
    emoji: meta.giftEmoji ?? gift?.emoji ?? null,
    valueDiamonds: giftValueDiamondsOf(meta),
    bonusInr: bonusInrOf(tx),
    from: { id: fromId, name: meta.userName ?? (fromId ? nameById.get(fromId) ?? null : null) },
    createdAt: tx.createdAt,
  };
}

export async function listGiftHistory(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);

  const transactions = await PartnerTransaction.find({ partnerId: req.actor!.id, type: "gift_bonus" })
    .sort({ createdAt: -1 })
    .skip((page - 1) * limit)
    .limit(limit);

  const missingNameIds = [
    ...new Set(
      transactions
        .filter((tx) => !giftMetaOf(tx).userName && giftMetaOf(tx).userId)
        .map((tx) => giftMetaOf(tx).userId as string)
    ),
  ];
  const users = missingNameIds.length ? await User.find({ _id: { $in: missingNameIds } }).select("name") : [];
  const nameById = new Map(users.map((u) => [String(u._id), u.name]));

  res.json({ page, limit, transactions: transactions.map((tx) => toGiftHistoryItem(tx, nameById)) });
}

export async function getGiftSummary(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const date = typeof req.query.date === "string" ? req.query.date : istDateString();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new HttpError(400, "date must be YYYY-MM-DD");
  const { start, end } = istDayRange(date);

  const bonuses = await PartnerTransaction.find({
    partnerId,
    type: "gift_bonus",
    createdAt: { $gte: start, $lte: end },
  }).select("amountDiamonds amountInr meta");

  const giftDiamondsTotal = bonuses.reduce((sum, tx) => sum + giftValueDiamondsOf(giftMetaOf(tx)), 0);
  const bonusTotalInr = roundInr(bonuses.reduce((sum, tx) => sum + bonusInrOf(tx), 0));

  res.json({
    date,
    giftsCount: bonuses.length,
    giftDiamondsTotal,
    bonusTotalInr,
  });
}
