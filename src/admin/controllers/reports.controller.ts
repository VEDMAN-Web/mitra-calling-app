import { Request, Response } from "express";
import { Types } from "mongoose";
import { Report, ReportStatus } from "../../models/Report";
import { HttpError } from "../../common/utils/HttpError";
import { deletePartnerAccount } from "./partners.controller";
import { deleteUserAccount } from "./users.controller";

type ReportAction = "none" | "delete_partner" | "delete_user";
const REPORT_ACTIONS: ReportAction[] = ["none", "delete_partner", "delete_user"];

type PopulatedRef = { _id: Types.ObjectId; name?: string } | null;

export async function listReports(req: Request, res: Response) {
  const status = req.query.status;
  if (status !== undefined && status !== "open" && status !== "resolved") {
    throw new HttpError(400, "status must be open or resolved");
  }
  const filter = status ? { status: status as ReportStatus } : {};

  const reports = await Report.find(filter)
    .sort({ createdAt: -1 })
    .populate("partnerId", "name")
    .populate("userId", "name");

  res.json({
    reports: reports.map((r) => {
      const partner = r.partnerId as unknown as PopulatedRef;
      const user = r.userId as unknown as PopulatedRef;
      return {
        id: String(r._id),
        status: r.status,
        reportedBy: r.reportedBy,
        reason: r.reason,
        note: r.note ?? null,
        partner: partner ? { id: String(partner._id), name: partner.name ?? null } : null,
        user: user ? { id: String(user._id), name: user.name ?? null } : null,
        createdAt: r.createdAt,
        resolvedAt: r.resolvedAt ?? null,
      };
    }),
  });
}

export async function resolveReport(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid report id");

  const { action } = req.body as { action?: ReportAction };
  if (action !== undefined && !REPORT_ACTIONS.includes(action)) {
    throw new HttpError(400, `action must be one of ${REPORT_ACTIONS.join(", ")}`);
  }

  const report = await Report.findById(id);
  if (!report) throw new HttpError(404, "Report not found");

  if (action === "delete_partner") {
    await deletePartnerAccount(String(report.partnerId));
  } else if (action === "delete_user") {
    await deleteUserAccount(String(report.userId));
  }

  report.status = "resolved";
  report.resolvedAt = new Date();
  await report.save();

  res.json({
    report: { id: String(report._id), status: report.status, resolvedAt: report.resolvedAt },
    action: action ?? "none",
  });
}
