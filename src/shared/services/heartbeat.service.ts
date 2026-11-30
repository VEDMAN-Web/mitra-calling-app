// NOTE: heartbeat timer lives in process memory. Assumes one backend process (PM2 single instance).
import { CallLog } from "../../models/CallLog";
import { Partner } from "../../models/Partner";
import { connectedIds } from "../../sockets/connections";

const HEARTBEAT_MS = 60 * 1000;

// One heartbeat: marks ongoing calls as active now, and refreshes lastSeenAt for connected partners.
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
}

export function startHeartbeat(): NodeJS.Timeout {
  return setInterval(() => {
    void heartbeatOnce();
  }, HEARTBEAT_MS);
}
