import { Request, Response } from "express";
import { Types } from "mongoose";
import { Block } from "../../models/Block";
import { Report, REPORT_REASONS, ReportReason } from "../../models/Report";
import { User } from "../../models/User";
import { HttpError } from "../../common/utils/HttpError";
import { toAbsoluteMediaUrl } from "../../config/upload";

const NOTE_MAX_LENGTH = 500;

function requireUserId(raw: unknown): string {
  const userId = String(raw);
  if (!Types.ObjectId.isValid(userId)) throw new HttpError(400, "Invalid user id");
  return userId;
}

async function requireUser(userId: string): Promise<void> {
  if (!(await User.exists({ _id: userId }))) throw new HttpError(404, "User not found");
}

// Idempotent: blocking twice keeps the first blockedAt.
export async function blockUser(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const userId = requireUserId(req.params.userId);
  await requireUser(userId);

  await Block.updateOne({ partnerId, userId }, { $setOnInsert: { createdAt: new Date() } }, { upsert: true });
  res.json({ userId, blocked: true });
}

export async function unblockUser(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const userId = requireUserId(req.params.userId);

  await Block.deleteOne({ partnerId, userId });
  res.json({ userId, blocked: false });
}

export async function listBlocks(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const blocks = await Block.find({ partnerId }).sort({ createdAt: -1 });
  const users = await User.find({ _id: { $in: blocks.map((b) => b.userId) } }).select("name avatarUrl imageUrl");
  const userById = new Map(users.map((u) => [String(u._id), u]));

  res.json({
    blocks: blocks.map((b) => {
      const user = userById.get(String(b.userId));
      return {
        id: String(b.userId),
        name: user?.name ?? null,
        avatarUrl: toAbsoluteMediaUrl(user?.avatarUrl || user?.imageUrl) ?? null,
        blockedAt: b.createdAt,
      };
    }),
  });
}

export async function createReport(req: Request, res: Response) {
  const partnerId = req.actor!.id;
  const body = (req.body ?? {}) as { userId?: unknown; reason?: unknown; note?: unknown };
  const userId = requireUserId(body.userId);

  if (!REPORT_REASONS.includes(body.reason as ReportReason)) {
    throw new HttpError(400, `reason must be one of ${REPORT_REASONS.join(", ")}`);
  }
  if (body.note !== undefined && (typeof body.note !== "string" || body.note.length > NOTE_MAX_LENGTH)) {
    throw new HttpError(400, `note must be a string of at most ${NOTE_MAX_LENGTH} characters`);
  }
  await requireUser(userId);

  const note = typeof body.note === "string" && body.note.trim() ? body.note.trim() : undefined;
  const report = await Report.create({ partnerId, userId, reason: body.reason as ReportReason, note });
  res.status(201).json({
    report: { id: String(report._id), status: report.status, reason: report.reason, createdAt: report.createdAt },
  });
}
