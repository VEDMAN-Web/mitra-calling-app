// Timer values for presence (online/offline) and calls.
// Each value can be overridden by an env var, so tests can use short times.
export const PRESENCE_GRACE_MS = Number(process.env.PRESENCE_GRACE_MS) || 60 * 60 * 1000; // 60 min
export const RING_TIMEOUT_MS = Number(process.env.RING_TIMEOUT_MS) || 10 * 1000; // 10 s
export const CALL_RECONNECT_GRACE_MS = Number(process.env.CALL_RECONNECT_GRACE_MS) || 20 * 1000; // 20 s
export const MAX_CLOUD_VIDEO_DURATION_MS = Number(process.env.MAX_CLOUD_VIDEO_DURATION_MS) || 3 * 60 * 1000; // 3 min
const rawUnarchiveHours = process.env.REAL_PARTNER_UNARCHIVE_HOURS?.trim();
export const DEFAULT_REAL_PARTNER_UNARCHIVE_HOURS =
  rawUnarchiveHours && Number.isFinite(Number(rawUnarchiveHours))
    ? Number(rawUnarchiveHours)
    : 4; // 4 hours default
