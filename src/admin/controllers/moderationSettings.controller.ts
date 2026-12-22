import { Request, Response } from "express";
import { getModerationSettings, updateModerationSettings } from "../../shared/services/moderationSettings.service";
import { parseModerationSettingsPatch } from "../../common/utils/moderationSettings";

export async function getAdminModerationSettings(_req: Request, res: Response) {
  res.json(await getModerationSettings());
}

export async function updateAdminModerationSettings(req: Request, res: Response) {
  const patch = parseModerationSettingsPatch(req.body);
  res.json(await updateModerationSettings(req.actor!.id, patch));
}
