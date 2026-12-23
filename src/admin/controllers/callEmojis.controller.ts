import { Request, Response } from "express";
import {
  createCallEmoji,
  deleteCallEmoji,
  listAllCallEmojis,
  updateCallEmoji,
} from "../../shared/services/callEmoji.service";

function serialize(e: Awaited<ReturnType<typeof listAllCallEmojis>>[number]) {
  return {
    id: String(e._id),
    emoji: e.emoji,
    label: e.label,
    isActive: e.isActive,
    sortOrder: e.sortOrder,
    createdAt: e.createdAt,
    updatedAt: e.updatedAt,
  };
}

export async function getAdminCallEmojis(_req: Request, res: Response) {
  const emojis = await listAllCallEmojis();
  res.json({ emojis: emojis.map(serialize) });
}

export async function postAdminCallEmoji(req: Request, res: Response) {
  const created = await createCallEmoji(req.body ?? {});
  res.status(201).json({ emoji: serialize(created) });
}

export async function putAdminCallEmoji(req: Request, res: Response) {
  const updated = await updateCallEmoji(String(req.params.id), req.body ?? {});
  res.json({ emoji: serialize(updated) });
}

export async function removeAdminCallEmoji(req: Request, res: Response) {
  await deleteCallEmoji(String(req.params.id));
  res.json({ ok: true });
}
