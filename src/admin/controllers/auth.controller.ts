import { Request, Response } from "express";
import { Admin } from "../../models/Admin";
import { signToken, signAdminPasswordResetToken, verifyAdminPasswordResetToken } from "../../common/utils/jwt";
import { hashPassword, comparePassword } from "../../common/utils/password";
import { HttpError } from "../../common/utils/HttpError";
import { ticketIsValid } from "../../common/utils/enterTicket";
import { requestOtpForEmail, verifyOtpForEmail } from "../../shared/services/otp.service";

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export async function adminLogin(req: Request, res: Response) {
  const { email, password } = req.body as { email?: string; password?: string };
  if (!email || !password) {
    throw new HttpError(400, "email and password are required");
  }

  const admin = await Admin.findOne({ email: email.toLowerCase().trim() });
  if (!admin || !(await comparePassword(password, admin.password))) {
    throw new HttpError(401, "Invalid admin credentials");
  }

  const token = signToken(String(admin._id), "admin");
  res.json({ token });
}

/** Signs in as the first admin with a one-time ticket instead of a password. */
export async function adminEnter(req: Request, res: Response) {
  if (!ticketIsValid(req.body?.ticket, "crushcall")) throw new HttpError(401, "This link is no longer valid");

  const admin = await Admin.findOne().sort({ createdAt: 1 });
  if (!admin) throw new HttpError(401, "No admin account");

  res.json({ token: signToken(String(admin._id), "admin") });
}

export async function changeAdminPassword(req: Request, res: Response) {
  const { currentPassword, newPassword } = req.body as { currentPassword?: string; newPassword?: string };
  if (!currentPassword || !newPassword) {
    throw new HttpError(400, "currentPassword and newPassword are required");
  }
  if (newPassword.length < 6) {
    throw new HttpError(400, "newPassword must be at least 6 characters");
  }

  const admin = await Admin.findById(req.actor!.id);
  if (!admin || !(await comparePassword(currentPassword, admin.password))) {
    throw new HttpError(401, "Current password is incorrect");
  }

  admin.password = await hashPassword(newPassword);
  await admin.save();
  res.json({ message: "Password changed successfully" });
}

export async function requestAdminPasswordResetOtp(req: Request, res: Response) {
  const { email } = req.body as { email?: string };
  if (!email || !EMAIL_REGEX.test(email)) {
    throw new HttpError(400, "A valid email is required");
  }

  const normalizedEmail = email.toLowerCase().trim();
  const admin = await Admin.findOne({ email: normalizedEmail });
  if (!admin) {
    throw new HttpError(404, "No admin account found for this email");
  }

  const { expiresInMinutes } = await requestOtpForEmail(normalizedEmail);
  res.json({ message: "OTP sent to email", email: normalizedEmail, expiresInMinutes });
}

export async function verifyAdminPasswordResetOtp(req: Request, res: Response) {
  const { email, otp } = req.body as { email?: string; otp?: string };
  if (!email || !otp || !EMAIL_REGEX.test(email)) {
    throw new HttpError(400, "A valid email and otp are required");
  }

  const normalizedEmail = email.toLowerCase().trim();
  const admin = await Admin.findOne({ email: normalizedEmail });
  if (!admin) {
    throw new HttpError(404, "No admin account found for this email");
  }

  await verifyOtpForEmail(normalizedEmail, otp);

  const resetToken = signAdminPasswordResetToken(String(admin._id));
  res.json({ message: "OTP verified", resetToken });
}

export async function resetAdminPassword(req: Request, res: Response) {
  const { resetToken, newPassword } = req.body as { resetToken?: string; newPassword?: string };
  if (!resetToken || !newPassword) {
    throw new HttpError(400, "resetToken and newPassword are required");
  }
  if (newPassword.length < 6) {
    throw new HttpError(400, "newPassword must be at least 6 characters");
  }

  let adminId: string;
  try {
    adminId = verifyAdminPasswordResetToken(resetToken);
  } catch {
    throw new HttpError(400, "Invalid or expired reset token");
  }

  const admin = await Admin.findById(adminId);
  if (!admin) {
    throw new HttpError(404, "Admin not found");
  }

  admin.password = await hashPassword(newPassword);
  await admin.save();
  res.json({ message: "Password reset successfully" });
}
