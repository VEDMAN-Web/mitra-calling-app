import { Request, Response } from "express";
import {
  createQuickMessage,
  deleteQuickMessage,
  listAllQuickMessages,
  updateQuickMessage,
} from "../../shared/services/quickMessage.service";

function serialize(m: Awaited<ReturnType<typeof listAllQuickMessages>>[number]) {
  return {
    id: String(m._id),
    text: m.text,
    isActive: m.isActive,
    sortOrder: m.sortOrder,
    createdAt: m.createdAt,
    updatedAt: m.updatedAt,
  };
}

export async function getAdminQuickMessages(_req: Request, res: Response) {
  const messages = await listAllQuickMessages();
  res.json({ messages: messages.map(serialize) });
}

export async function postAdminQuickMessage(req: Request, res: Response) {
  const created = await createQuickMessage(req.body ?? {});
  res.status(201).json({ message: serialize(created) });
}

export async function putAdminQuickMessage(req: Request, res: Response) {
  const updated = await updateQuickMessage(String(req.params.id), req.body ?? {});
  res.json({ message: serialize(updated) });
}

export async function removeAdminQuickMessage(req: Request, res: Response) {
  await deleteQuickMessage(String(req.params.id));
  res.json({ ok: true });
}
