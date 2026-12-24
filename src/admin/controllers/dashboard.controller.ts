import { Request, Response } from "express";
import { PaymentOrder } from "../../models/PaymentOrder";
import { User } from "../../models/User";
import { QueryFilter } from "mongoose";
import { Partner, IPartner } from "../../models/Partner";
import { CallLog } from "../../models/CallLog";
import { Report } from "../../models/Report";
import { connectedIds } from "../../sockets/connections";

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

// Start of "today" in India time, as a real UTC Date.
function startOfTodayIst(now = new Date()): Date {
  const istMs = now.getTime() + IST_OFFSET_MS;
  return new Date(istMs - (istMs % DAY_MS) - IST_OFFSET_MS);
}

async function paidBetween(from: Date, to: Date): Promise<{ amountPaise: number; count: number }> {
  const [row] = await PaymentOrder.aggregate<{ amountPaise: number; count: number }>([
    { $match: { status: "paid", paidAt: { $gte: from, $lt: to } } },
    { $group: { _id: null, amountPaise: { $sum: "$amountPaise" }, count: { $sum: 1 } } },
  ]);
  return { amountPaise: row?.amountPaise ?? 0, count: row?.count ?? 0 };
}

// An approved partner's profile is unfinished when a profile photo, preview clip, gallery image or video is missing.
const INCOMPLETE_PROFILE_FILTER: QueryFilter<IPartner> = {
  verificationStatus: "approved",
  $or: [
    { avatarUrl: { $in: [null, ""] } },
    { previewUrl: { $in: [null, ""] } },
    { assets: { $exists: false } },
    { assets: { $size: 0 } },
    { videos: { $exists: false } },
    { videos: { $size: 0 } },
  ],
};

export async function getDashboard(_req: Request, res: Response) {
  const now = new Date();
  const todayStart = startOfTodayIst(now);
  const yesterdayStart = new Date(todayStart.getTime() - DAY_MS);

  const realPartners = await Partner.find({ isReal: true }).select("_id isOnline").lean();
  const realPartnerIds = realPartners.map((p) => p._id);

  const [
    moneyToday,
    moneyYesterday,
    newUsersToday,
    totalUsers,
    callsToday,
    pendingApprovals,
    openReports,
    incompleteProfiles,
  ] = await Promise.all([
    paidBetween(todayStart, now),
    paidBetween(yesterdayStart, todayStart),
    User.countDocuments({ createdAt: { $gte: todayStart } }),
    User.countDocuments({}),
    CallLog.countDocuments({
      partnerId: { $in: realPartnerIds },
      requestedAt: { $gte: todayStart },
      acceptedAt: { $exists: true },
    }),
    Partner.countDocuments({ verificationStatus: "in_review" }),
    Report.countDocuments({ status: "open" }),
    Partner.countDocuments(INCOMPLETE_PROFILE_FILTER),
  ]);

  res.json({
    generatedAt: now,
    todayStartedAt: todayStart,
    money: {
      todayPaise: moneyToday.amountPaise,
      todayPayments: moneyToday.count,
      yesterdayPaise: moneyYesterday.amountPaise,
      differenceFromYesterdayPaise: moneyToday.amountPaise - moneyYesterday.amountPaise,
    },
    users: {
      usingNow: connectedIds("user").length,
      newToday: newUsersToday,
      total: totalUsers,
    },
    partners: {
      realOnline: realPartners.filter((p) => p.isOnline).length,
      realTotal: realPartners.length,
    },
    calls: {
      realToday: callsToday,
    },
    jobs: {
      pendingApprovals,
      openReports,
      incompleteProfiles,
    },
  });
}
