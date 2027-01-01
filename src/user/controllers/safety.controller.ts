import { Request, Response } from "express";
import { Types } from "mongoose";
import { Block } from "../../models/Block";
import { Report, REPORT_REASONS, ReportReason } from "../../models/Report";
import { Partner } from "../../models/Partner";
import { HttpError } from "../../common/utils/HttpError";
import { toAbsoluteMediaUrl } from "../../config/upload";

const NOTE_MAX_LENGTH = 500;

function requirePartnerId(raw: unknown): string {
  const partnerId = String(raw);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");
  return partnerId;
}

async function requirePartner(partnerId: string): Promise<void> {
  if (!(await Partner.exists({ _id: partnerId }))) throw new HttpError(404, "Partner not found");
}

// Idempotent: blocking twice keeps the first blockedAt.
export async function blockPartner(req: Request, res: Response) {
  const userId = req.userId!;
  const partnerId = requirePartnerId(req.params.partnerId);
  await requirePartner(partnerId);

  await Block.updateOne(
    { partnerId, userId, blockedBy: "user" },
    { $setOnInsert: { createdAt: new Date() } },
    { upsert: true }
  );
  res.json({ partnerId, blocked: true });
}

export async function unblockPartner(req: Request, res: Response) {
  const userId = req.userId!;
  const partnerId = requirePartnerId(req.params.partnerId);
  // Only the user's own block is removed; a partner's block on this user stays.
  await Block.deleteOne({ partnerId, userId, blockedBy: "user" });
  res.json({ partnerId, blocked: false });
}

export async function listBlockedPartners(req: Request, res: Response) {
  const page = Math.max(1, Math.floor(Number(req.query.page) || 1));
  const limit = Math.min(50, Math.max(1, Math.floor(Number(req.query.limit) || 20)));
  const filter = { userId: req.userId!, blockedBy: "user" as const };

  const [total, blocks] = await Promise.all([
    Block.countDocuments(filter),
    Block.find(filter)
      .sort({ createdAt: -1, _id: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
  ]);
  const partners = await Partner.find({ _id: { $in: blocks.map((b) => b.partnerId) } }).select("name age avatarUrl");
  const partnersById = new Map(partners.map((p) => [String(p._id), p]));

  res.json({
    page,
    limit,
    total,
    hasMore: page * limit < total,
    // A deleted partner keeps its row (with no name) so it can still be unblocked.
    blocks: blocks.map((b) => {
      const partner = partnersById.get(String(b.partnerId));
      return {
        partnerId: String(b.partnerId),
        name: partner?.name ?? null,
        age: partner?.age ?? null,
        avatarUrl: toAbsoluteMediaUrl(partner?.avatarUrl) ?? null,
        blockedAt: b.createdAt,
      };
    }),
  });
}

export async function reportPartner(req: Request, res: Response) {
  const userId = req.userId!;
  const body = (req.body ?? {}) as { partnerId?: unknown; reason?: unknown; note?: unknown };
  const partnerId = requirePartnerId(body.partnerId);

  if (!REPORT_REASONS.includes(body.reason as ReportReason)) {
    throw new HttpError(400, `reason must be one of ${REPORT_REASONS.join(", ")}`);
  }
  if (body.note !== undefined && (typeof body.note !== "string" || body.note.length > NOTE_MAX_LENGTH)) {
    throw new HttpError(400, `note must be a string of at most ${NOTE_MAX_LENGTH} characters`);
  }
  await requirePartner(partnerId);

  const hasOpenReport = await Report.exists({ partnerId, userId, reportedBy: "user", status: "open" });
  if (hasOpenReport) throw new HttpError(409, "You already have an open report against this partner");

  const note = typeof body.note === "string" && body.note.trim() ? body.note.trim() : undefined;
  const report = await Report.create({ partnerId, userId, reason: body.reason as ReportReason, note, reportedBy: "user" });
  res.status(201).json({
    report: { id: String(report._id), status: report.status, reason: report.reason, createdAt: report.createdAt },
  });
}
