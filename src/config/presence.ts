// Timer values for presence (online/offline) and calls.
// Each value can be overridden by an env var, so tests can use short times.
export const PRESENCE_GRACE_MS = Number(process.env.PRESENCE_GRACE_MS) || 60 * 60 * 1000; // 60 min
export const RING_TIMEOUT_MS = Number(process.env.RING_TIMEOUT_MS) || 30 * 1000; // 30 s
export const CALL_RECONNECT_GRACE_MS = Number(process.env.CALL_RECONNECT_GRACE_MS) || 20 * 1000; // 20 s
