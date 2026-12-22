import { HttpError } from "./HttpError";

export const MODERATION_BOOLEAN_FIELDS = ["enabled", "scanAdmin"] as const;
export const MODERATION_NUMBER_FIELDS = ["threshold", "videoThreshold"] as const;
const ALL_FIELDS = [...MODERATION_BOOLEAN_FIELDS, ...MODERATION_NUMBER_FIELDS] as readonly string[];

type BooleanField = (typeof MODERATION_BOOLEAN_FIELDS)[number];
type NumberField = (typeof MODERATION_NUMBER_FIELDS)[number];

// A value sets the field; null clears it (back to .env / the built-in default).
export type ModerationSettingsPatch = Partial<Record<BooleanField, boolean | null> & Record<NumberField, number | null>>;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

// Validates an admin PUT body like { threshold: 0.85, enabled: true } and returns only the fields that were sent.
// Unknown keys are rejected so a typo cannot silently do nothing. A limit must be above 0 (0 would reject everything).
export function parseModerationSettingsPatch(body: unknown): ModerationSettingsPatch {
  if (!isPlainObject(body)) throw new HttpError(400, "Body must be an object like { threshold: 0.8, enabled: true }");

  const patch: Record<string, boolean | number | null> = {};
  for (const [key, value] of Object.entries(body)) {
    if (!ALL_FIELDS.includes(key)) throw new HttpError(400, `Unknown field "${key}" (use ${ALL_FIELDS.join(", ")})`);

    if (value === null) {
      patch[key] = null;
    } else if ((MODERATION_BOOLEAN_FIELDS as readonly string[]).includes(key)) {
      if (typeof value !== "boolean") throw new HttpError(400, `${key} must be true or false`);
      patch[key] = value;
    } else {
      if (typeof value !== "number" || !Number.isFinite(value) || value <= 0 || value > 1) {
        throw new HttpError(400, `${key} must be a number above 0 and up to 1 (for example 0.8)`);
      }
      patch[key] = value;
    }
  }

  if (Object.keys(patch).length === 0) throw new HttpError(400, "Send at least one setting to update");
  return patch as ModerationSettingsPatch;
}
