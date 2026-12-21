import { HttpError } from "./HttpError";
import { APP_LINK_APPS, APP_LINK_FIELDS, AppLinkApp, AppLinkField } from "../../config/appLinks";

const MAX_URL_LENGTH = 2048;

export type AppLinksPatch = Partial<Record<AppLinkApp, Partial<Record<AppLinkField, string>>>>;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseUrl(label: string, value: unknown): string {
  if (typeof value !== "string" || !value.trim()) throw new HttpError(400, `${label} must be a non-empty string`);
  const trimmed = value.trim();
  if (trimmed.length > MAX_URL_LENGTH) throw new HttpError(400, `${label} is too long`);
  let url: URL;
  try {
    url = new URL(trimmed);
  } catch {
    throw new HttpError(400, `${label} must be a valid URL`);
  }
  if (url.protocol !== "https:") throw new HttpError(400, `${label} must start with https://`);
  return trimmed;
}

// Validates an admin PUT body like { user: { termsUrl }, partner: { helpUrl } } and returns only the
// fields that were sent. Unknown keys are rejected so a typo cannot silently do nothing.
export function parseAppLinksPatch(body: unknown): AppLinksPatch {
  if (!isPlainObject(body)) throw new HttpError(400, "Body must be an object like { user: {...}, partner: {...} }");

  const patch: AppLinksPatch = {};
  for (const [app, fields] of Object.entries(body)) {
    if (!(APP_LINK_APPS as readonly string[]).includes(app)) throw new HttpError(400, `Unknown app "${app}" (use user or partner)`);
    if (!isPlainObject(fields)) throw new HttpError(400, `${app} must be an object`);

    const set: Partial<Record<AppLinkField, string>> = {};
    for (const [field, value] of Object.entries(fields)) {
      if (!(APP_LINK_FIELDS as readonly string[]).includes(field)) {
        throw new HttpError(400, `Unknown field "${app}.${field}" (use ${APP_LINK_FIELDS.join(", ")})`);
      }
      set[field as AppLinkField] = parseUrl(`${app}.${field}`, value);
    }
    if (Object.keys(set).length > 0) patch[app as AppLinkApp] = set;
  }

  if (Object.keys(patch).length === 0) throw new HttpError(400, "Send at least one link to update");
  return patch;
}
