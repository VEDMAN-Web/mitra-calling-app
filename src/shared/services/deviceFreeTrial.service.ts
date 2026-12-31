import { DeviceFreeTrial, IDeviceFreeTrial } from "../../models/DeviceFreeTrial";
import { IUser, User } from "../../models/User";

// How many free calls a new user/device gets.
export const FREE_CALLS_LIMIT = 3;

const INVALID_DEVICE_IDS = new Set(["null", "undefined", "unknown", "none", "n/a", "0"]);

export function normalizeDeviceId(raw: unknown): string | undefined {
  if (typeof raw !== "string") return undefined;
  const trimmed = raw.trim();
  if (trimmed.length < 8 || trimmed.length > 128) return undefined;
  if (INVALID_DEVICE_IDS.has(trimmed.toLowerCase())) return undefined;
  return trimmed;
}

async function ensureDeviceTrial(deviceId: string, seedFreeCallsUsed = 0): Promise<IDeviceFreeTrial> {
  const existing = await DeviceFreeTrial.findOne({ deviceId });
  if (existing) return existing;

  let seed = seedFreeCallsUsed;
  if (seed <= 0) {
    // Backfill from any pre-existing user on this device (e.g. a guest who used free calls before this rollout).
    const prior = await User.findOne({ $or: [{ deviceId }, { lastDeviceId: deviceId }] })
      .sort({ freeCallsUsed: -1 })
      .select("freeCallsUsed");
    if (prior?.freeCallsUsed) seed = prior.freeCallsUsed;
  }
  const initialUsed = Math.max(0, Math.min(FREE_CALLS_LIMIT, seed));

  try {
    const doc = await DeviceFreeTrial.findOneAndUpdate(
      { deviceId },
      { $setOnInsert: { deviceId, freeCallsUsed: initialUsed } },
      { new: true, upsert: true }
    );
    return doc!;
  } catch (err) {
    if ((err as { code?: number }).code === 11000) {
      const raced = await DeviceFreeTrial.findOne({ deviceId });
      if (raced) return raced;
    }
    throw err;
  }
}

/**
 * Computes initial free-trial fields for a newly created user based on the device's remaining quota.
 */
export async function getDeviceTrialForNewUser(
  deviceId?: string
): Promise<{ freeCallsUsed: number; freeCallAvailable: boolean }> {
  if (!deviceId) {
    return { freeCallsUsed: 0, freeCallAvailable: true };
  }
  const device = await ensureDeviceTrial(deviceId, 0);
  const freeCallsUsed = Math.min(FREE_CALLS_LIMIT, device.freeCallsUsed);
  return {
    freeCallsUsed,
    freeCallAvailable: freeCallsUsed < FREE_CALLS_LIMIT,
  };
}

/**
 * Syncs an existing user's free-trial eligibility with the device they just logged in from,
 * updating `lastDeviceId` without touching the guest-only unique `deviceId` field.
 */
export async function syncUserDeviceFreeTrial(user: IUser, deviceId?: string): Promise<void> {
  if (!deviceId) return;

  // Only carry over prior account usage on initial insert when this account already belonged to this device.
  const sameAccountDevice = user.deviceId === deviceId || user.lastDeviceId === deviceId;
  const device = await ensureDeviceTrial(deviceId, sameAccountDevice ? user.freeCallsUsed ?? 0 : 0);

  const updates: Record<string, unknown> = {};
  if (user.lastDeviceId !== deviceId) {
    updates.lastDeviceId = deviceId;
    user.lastDeviceId = deviceId;
  }

  const effectiveUsed = Math.max(user.freeCallsUsed ?? 0, device.freeCallsUsed);
  const effectiveAvailable = Boolean(user.freeCallAvailable) && device.freeCallsUsed < FREE_CALLS_LIMIT;

  if (effectiveUsed !== user.freeCallsUsed) {
    updates.freeCallsUsed = effectiveUsed;
    user.freeCallsUsed = effectiveUsed;
  }
  if (effectiveAvailable !== user.freeCallAvailable) {
    updates.freeCallAvailable = effectiveAvailable;
    user.freeCallAvailable = effectiveAvailable;
  }

  if (Object.keys(updates).length > 0) {
    await User.updateOne({ _id: user._id }, { $set: updates });
  }
}

/**
 * Checks whether a user can still receive a free call, factoring in their device's shared quota.
 */
export async function getEffectiveFreeCallAvailable(user: {
  _id?: unknown;
  freeCallAvailable?: boolean;
  deviceId?: string;
  lastDeviceId?: string;
}): Promise<boolean> {
  if (!user.freeCallAvailable) return false;
  const devId = user.lastDeviceId || user.deviceId;
  if (!devId) return true;

  const device = await DeviceFreeTrial.findOne({ deviceId: devId }).select("freeCallsUsed");
  if (device && device.freeCallsUsed >= FREE_CALLS_LIMIT) {
    if (user._id) {
      await User.updateOne({ _id: user._id }, { $set: { freeCallAvailable: false } }).catch(() => {});
    }
    return false;
  }
  return true;
}

/**
 * Atomically claims one free call slot on the device (up to FREE_CALLS_LIMIT).
 * Returns false if the device has already used all free calls.
 */
export async function claimDeviceFreeCallSlot(deviceId: string, priorAccountUsed = 0): Promise<boolean> {
  await ensureDeviceTrial(deviceId, priorAccountUsed);
  const claimed = await DeviceFreeTrial.findOneAndUpdate(
    { deviceId, freeCallsUsed: { $lt: FREE_CALLS_LIMIT } },
    { $inc: { freeCallsUsed: 1 } },
    { new: true }
  );
  return Boolean(claimed);
}
