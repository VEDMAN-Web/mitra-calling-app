import { Request, Response } from "express";
import { CallLog } from "../../models/CallLog";

// Agora's own usage is not read yet (that needs the account's Customer ID/Secret), so the minutes are worked out
// from our own call logs. Agora bills every person in a channel separately and rounds each session up to a whole
// minute, so a call is counted as: minutes rounded up x 2 people. It is an estimate and can differ a little.
const DEFAULT_START = "2026-12-22T16:10:00.000Z"; // first call on the current Agora account
const DEFAULT_FREE_MINUTES = 10000;
const PEOPLE_PER_CALL = 2;
const SHORT_CALL_SECONDS = 5;
const CACHE_TTL_MS = 5 * 60 * 1000;

export type AgoraUsage = {
  estimated: true;
  usedMinutes: number;
  limitMinutes: number;
  percentUsed: number;
  since: string;
  calls: number;
  realMinutes: number;
  recordedMinutes: number;
  shortCalls: number;
  updatedAt: string;
};

let cache: { at: number; value: AgoraUsage } | null = null;

// Calls made on an older Agora account are not counted: counting starts at AGORA_USAGE_START, and Agora's monthly
// free minutes start again on the 1st (UTC).
function countingStart(now: Date): Date {
  const configured = new Date(process.env.AGORA_USAGE_START || DEFAULT_START);
  const accountStart = Number.isNaN(configured.getTime()) ? new Date(DEFAULT_START) : configured;
  const monthStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
  return accountStart > monthStart ? accountStart : monthStart;
}

function freeMinutes(): number {
  const configured = Number(process.env.AGORA_FREE_MINUTES);
  return Number.isFinite(configured) && configured > 0 ? configured : DEFAULT_FREE_MINUTES;
}

async function countUsage(): Promise<AgoraUsage> {
  const now = new Date();
  const since = countingStart(now);

  const rows = await CallLog.aggregate<{
    _id: boolean;
    calls: number;
    roundedMinutes: number;
    shortCalls: number;
  }>([
    { $match: { acceptedAt: { $gte: since } } },
    {
      $addFields: {
        seconds: {
          $ifNull: [
            "$durationSeconds",
            { $divide: [{ $subtract: [{ $ifNull: ["$endedAt", "$acceptedAt"] }, "$acceptedAt"] }, 1000] },
          ],
        },
      },
    },
    {
      $group: {
        _id: { $ifNull: ["$isCloudVideo", false] },
        calls: { $sum: 1 },
        roundedMinutes: { $sum: { $ceil: { $divide: ["$seconds", 60] } } },
        shortCalls: { $sum: { $cond: [{ $lte: ["$seconds", SHORT_CALL_SECONDS] }, 1, 0] } },
      },
    },
  ]);

  const recorded = rows.find((r) => r._id === true);
  const real = rows.find((r) => r._id === false);
  const realMinutes = (real?.roundedMinutes ?? 0) * PEOPLE_PER_CALL;
  const recordedMinutes = (recorded?.roundedMinutes ?? 0) * PEOPLE_PER_CALL;
  const usedMinutes = realMinutes + recordedMinutes;
  const limitMinutes = freeMinutes();

  return {
    estimated: true,
    usedMinutes,
    limitMinutes,
    percentUsed: Math.round((usedMinutes / limitMinutes) * 1000) / 10,
    since: since.toISOString(),
    calls: (real?.calls ?? 0) + (recorded?.calls ?? 0),
    realMinutes,
    recordedMinutes,
    shortCalls: (real?.shortCalls ?? 0) + (recorded?.shortCalls ?? 0),
    updatedAt: now.toISOString(),
  };
}

export async function getAdminAgoraUsage(_req: Request, res: Response) {
  if (!cache || Date.now() - cache.at > CACHE_TTL_MS) {
    cache = { at: Date.now(), value: await countUsage() };
  }
  res.json(cache.value);
}
