import mongoose from "mongoose";
import { ModerationSettings } from "../../models/ModerationSettings";
import { AdminActivityLog } from "../../models/AdminActivityLog";
import { moderationConfig, moderationEnvDefaults } from "../../common/moderation/config";
import { ModerationOverrides, setModerationOverrides } from "../../common/moderation/overrides";
import { ModerationSettingsPatch } from "../../common/utils/moderationSettings";

// Other server instances pick up a change within this long; the instance that handled the PUT sees it immediately.
const REFRESH_EVERY_MS = 30000;
let lastLoadedAt = 0;

export interface ModerationSettingsView {
  enabled: boolean;
  threshold: number;
  videoThreshold: number;
  scanAdmin: boolean;
}

export interface ModerationSettingsResult {
  // What the server uses right now.
  settings: ModerationSettingsView;
  // What would be used if the admin cleared every setting (.env / built-in defaults).
  defaults: ModerationSettingsView;
  // Which fields the admin has set (the rest follow the defaults).
  custom: Partial<ModerationSettingsView>;
  updatedAt: Date | null;
}

function overridesFrom(doc: Partial<ModerationOverrides> | null): ModerationOverrides {
  const out: ModerationOverrides = {};
  if (typeof doc?.enabled === "boolean") out.enabled = doc.enabled;
  if (typeof doc?.scanAdmin === "boolean") out.scanAdmin = doc.scanAdmin;
  if (typeof doc?.threshold === "number") out.threshold = doc.threshold;
  if (typeof doc?.videoThreshold === "number") out.videoThreshold = doc.videoThreshold;
  return out;
}

// Reads the admin's settings from the database into memory. Never throws: on a database problem the previous values stay.
export async function loadModerationOverrides(): Promise<void> {
  try {
    const doc = await ModerationSettings.findOne().lean();
    setModerationOverrides(overridesFrom(doc));
    lastLoadedAt = Date.now();
  } catch (err) {
    console.error("[moderation] could not load admin settings:", err instanceof Error ? err.message : err);
  }
}

// Called before every scan. Cheap: hits the database at most once per REFRESH_EVERY_MS, and only when connected.
export async function refreshModerationOverridesIfStale(): Promise<void> {
  if (Date.now() - lastLoadedAt < REFRESH_EVERY_MS) return;
  if (mongoose.connection.readyState !== 1) return;
  lastLoadedAt = Date.now(); // set first so a burst of uploads triggers one query, not many
  await loadModerationOverrides();
}

export async function getModerationSettings(): Promise<ModerationSettingsResult> {
  const doc = await ModerationSettings.findOne().lean();
  setModerationOverrides(overridesFrom(doc));
  lastLoadedAt = Date.now();

  const cfg = moderationConfig();
  const { enabled, threshold, videoThreshold, scanAdmin } = cfg;
  return {
    settings: { enabled, threshold, videoThreshold, scanAdmin },
    defaults: moderationEnvDefaults(),
    custom: overridesFrom(doc),
    updatedAt: doc?.updatedAt ?? null,
  };
}

export async function updateModerationSettings(adminId: string, patch: ModerationSettingsPatch): Promise<ModerationSettingsResult> {
  const $set: Record<string, unknown> = { updatedBy: adminId };
  const $unset: Record<string, 1> = {};
  for (const [key, value] of Object.entries(patch)) {
    if (value === null) $unset[key] = 1;
    else $set[key] = value;
  }

  const update: Record<string, unknown> = { $set };
  if (Object.keys($unset).length > 0) update.$unset = $unset;
  const doc = await ModerationSettings.findOneAndUpdate({}, update, { new: true, upsert: true, runValidators: true });

  await AdminActivityLog.create({
    adminId,
    action: "moderation_settings_update",
    targetType: "moderation_settings",
    targetId: String(doc._id),
    meta: { changed: patch },
  });

  return getModerationSettings();
}
