// NOTE: heartbeat timer lives in process memory. Assumes one backend process (PM2 single instance).
import { CallLog } from "../../models/CallLog";
import { Partner } from "../../models/Partner";
import { connectedIds } from "../../sockets/connections";
import { onlineSecondsToday } from "./presence.service";
import { awardFixedPayIfEligible } from "./wallet.service";
import { istDateString } from "../../common/utils/istDay";

const HEARTBEAT_MS = 60 * 1000;

// One heartbeat: marks ongoing calls as active now, refreshes lastSeenAt for connected partners,
// and credits fixed pay to anyone who has now been online long enough today.
export async function heartbeatOnce(): Promise<void> {
  const now = new Date();
  try {
    await CallLog.updateMany({ status: "ongoing" }, { $set: { lastActiveAt: now } });
  } catch (err) {
    console.error("Heartbeat: failed to update ongoing calls", err);
  }
  try {
    const partnerIds = connectedIds("partner");
    if (partnerIds.length > 0) {
      await Partner.updateMany({ _id: { $in: partnerIds } }, { $set: { lastSeenAt: now } });
    }
  } catch (err) {
    console.error("Heartbeat: failed to update partner lastSeenAt", err);
  }
  try {
    const onlinePartners = await Partner.find({ isOnline: true }).select("_id");
    const today = istDateString(now);
    for (const partner of onlinePartners) {
      const partnerId = String(partner._id);
      const onlineSeconds = await onlineSecondsToday(partnerId, now);
      await awardFixedPayIfEligible(partnerId, today, onlineSeconds);
    }
  } catch (err) {
    console.error("Heartbeat: failed to check fixed pay eligibility", err);
  }
}

export function startHeartbeat(): NodeJS.Timeout {
  return setInterval(() => {
    void heartbeatOnce();
  }, HEARTBEAT_MS);
}
