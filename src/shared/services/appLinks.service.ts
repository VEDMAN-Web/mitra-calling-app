import { AppLinks } from "../../models/AppLinks";
import { AdminActivityLog } from "../../models/AdminActivityLog";
import { APP_LINK_APPS, APP_LINK_FIELDS, AppLinks as AppLinksView, DEFAULT_APP_LINKS } from "../../config/appLinks";
import { AppLinksPatch } from "../../common/utils/appLinks";

export interface AppLinksResult {
  links: AppLinksView;
  updatedAt: Date | null;
}

// Stored value if admin set one, otherwise the default, so the apps always get all six links.
export async function getAppLinks(): Promise<AppLinksResult> {
  const doc = await AppLinks.findOne().lean();
  const links = {} as AppLinksView;
  for (const app of APP_LINK_APPS) {
    links[app] = {} as AppLinksView[typeof app];
    for (const field of APP_LINK_FIELDS) {
      links[app][field] = doc?.[app]?.[field] || DEFAULT_APP_LINKS[app][field];
    }
  }
  return { links, updatedAt: doc?.updatedAt ?? null };
}

export async function updateAppLinks(adminId: string, patch: AppLinksPatch): Promise<AppLinksResult> {
  const $set: Record<string, string> = { updatedBy: adminId };
  for (const app of APP_LINK_APPS) {
    for (const field of APP_LINK_FIELDS) {
      const value = patch[app]?.[field];
      if (value) $set[`${app}.${field}`] = value;
    }
  }

  const doc = await AppLinks.findOneAndUpdate({}, { $set }, { new: true, upsert: true });
  await AdminActivityLog.create({
    adminId,
    action: "app_links_update",
    targetType: "app_links",
    targetId: String(doc._id),
    meta: { changed: patch },
  });

  return getAppLinks();
}
