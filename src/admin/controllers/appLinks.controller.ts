import { Request, Response } from "express";
import { getAppLinks, updateAppLinks } from "../../shared/services/appLinks.service";
import { parseAppLinksPatch } from "../../common/utils/appLinks";

export async function getAdminAppLinks(_req: Request, res: Response) {
  res.json(await getAppLinks());
}

export async function updateAdminAppLinks(req: Request, res: Response) {
  const patch = parseAppLinksPatch(req.body);
  res.json(await updateAppLinks(req.actor!.id, patch));
}
