// NOTE: offline grace timers live in process memory. Assumes one backend process (PM2 single instance).
import { Partner } from "../../models/Partner";
import { Attendance } from "../../models/Attendance";
import { PRESENCE_GRACE_MS } from "../../config/presence";
import { istDateString, istDayRange } from "../../common/utils/istDay";
import { isConnected } from "../../sockets/connections";
import { broadcastPartnerStatus } from "../../sockets/chat.socket";
import { awardFixedPayIfEligible } from "./wallet.service";

const offlineTimers = new Map<string, NodeJS.Timeout>();

function clearOfflineTimer(partnerId: string): void {
  const timer = offlineTimers.get(partnerId);
  if (timer) {
    clearTimeout(timer);
    offlineTimers.delete(partnerId);
  }
}

function secondsBetween(from: Date, to: Date): number {
  return Math.max(0, Math.round((to.getTime() - from.getTime()) / 1000));
}

export async function goOnline(partnerId: string): Promise<void> {
  const now = new Date();
  // findOneAndUpdate (new: false) returns the pre-update doc atomically, so we know whether this
  // call actually flipped her online - that's what decides whether to broadcast the status event.
  const previous = await Partner.findOneAndUpdate(
    { _id: partnerId },
    { $set: { isOnline: true } },
    { new: false }
  ).select("isOnline onlineSince");
  if (!previous?.onlineSince) {
    await Partner.updateOne({ _id: partnerId }, { $set: { onlineSince: now } });
  }
  await Attendance.findOneAndUpdate(
    { partnerId, date: istDateString(now) },
    { $setOnInsert: { firstOnlineAt: now } },
    { upsert: true }
  );
  // Online over REST with no socket: the grace timer still applies, so she is not stuck online forever.
  if (!isConnected("partner", partnerId)) scheduleOffline(partnerId, now);
  if (!previous?.isOnline) broadcastPartnerStatus(partnerId, "online", now);
}

export async function goOffline(partnerId: string, at: Date = new Date()): Promise<void> {
  clearOfflineTimer(partnerId);
  // Non-real partners always stay isOnline=true, so this is a no-op for them (filter won't match).
  const previous = await Partner.findOneAndUpdate(
    { _id: partnerId, isReal: true },
    { $set: { isOnline: false }, $unset: { onlineSince: 1 } },
    { new: false }
  ).select("onlineSince isOnline");

  if (previous?.onlineSince) {
    const date = istDateString(previous.onlineSince);
    const attendance = await Attendance.findOneAndUpdate(
      { partnerId, date },
      {
        $inc: { onlineSeconds: secondsBetween(previous.onlineSince, at) },
        $setOnInsert: { firstOnlineAt: previous.onlineSince },
      },
      { upsert: true, new: true }
    );
    await awardFixedPayIfEligible(partnerId, date, attendance.onlineSeconds).catch((err) =>
      console.error(`Wallet: failed to check fixed pay for partner ${partnerId}`, err)
    );
  }
  if (previous?.isOnline) broadcastPartnerStatus(partnerId, "offline", at);
}

function scheduleOffline(partnerId: string, disconnectedAt: Date): void {
  clearOfflineTimer(partnerId);
  const timer = setTimeout(async () => {
    offlineTimers.delete(partnerId);
    try {
      if (isConnected("partner", partnerId)) return;
      const partner = await Partner.findById(partnerId).select("isOnline");
      if (partner?.isOnline) await goOffline(partnerId, disconnectedAt);
    } catch (err) {
      console.error(`Presence: failed to switch partner ${partnerId} offline`, err);
    }
  }, PRESENCE_GRACE_MS);
  offlineTimers.set(partnerId, timer);
}

export async function partnerConnected(partnerId: string): Promise<void> {
  clearOfflineTimer(partnerId);
  try {
    await Partner.updateOne({ _id: partnerId }, { $set: { lastSeenAt: new Date() } });
  } catch (err) {
    console.error(`Presence: failed to record connect for partner ${partnerId}`, err);
  }
}

export async function partnerDisconnected(partnerId: string): Promise<void> {
  if (isConnected("partner", partnerId)) return;
  const disconnectedAt = new Date();
  try {
    const partner = await Partner.findById(partnerId).select("isOnline");
    await Partner.updateOne({ _id: partnerId }, { $set: { lastSeenAt: disconnectedAt } });
    if (partner?.isOnline) scheduleOffline(partnerId, disconnectedAt);
  } catch (err) {
    console.error(`Presence: failed to handle disconnect for partner ${partnerId}`, err);
  }
}

// After a restart nobody is connected yet, so every partner still marked online gets the grace timer.
export async function sweepOnStartup(): Promise<void> {
  try {
    const now = new Date();
    const onlinePartners = await Partner.find({ isOnline: true }).select("_id lastSeenAt");
    for (const partner of onlinePartners) {
      // Online time is counted up to the last heartbeat, not up to the restart.
      scheduleOffline(String(partner._id), partner.lastSeenAt ?? now);
    }
  } catch (err) {
    console.error("Presence: startup sweep failed", err);
  }
}

// Online seconds for today (IST): finished sessions plus the running session, if any.
export async function onlineSecondsToday(partnerId: string, now: Date = new Date()): Promise<number> {
  const today = istDateString(now);
  const attendance = await Attendance.findOne({ partnerId, date: today }).select("onlineSeconds");
  let total = attendance?.onlineSeconds ?? 0;

  const partner = await Partner.findById(partnerId).select("isOnline onlineSince");
  if (partner?.isOnline && partner.onlineSince) {
    const dayStart = istDayRange(today).start;
    const from = partner.onlineSince > dayStart ? partner.onlineSince : dayStart;
    total += secondsBetween(from, now);
  }
  return total;
}
