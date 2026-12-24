import { Request, Response } from "express";
import { listActiveCallEmojis } from "../services/callEmoji.service";

export async function listCallEmojis(_req: Request, res: Response) {
  const emojis = await listActiveCallEmojis();
  res.json({ emojis });
}
