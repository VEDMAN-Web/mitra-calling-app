import { Request, Response } from "express";
import { getStorageUsage } from "../../common/utils/storage";

export async function getAdminStorageUsage(_req: Request, res: Response) {
  res.json(await getStorageUsage());
}
