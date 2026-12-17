import { Otp } from "../../models/Otp";
import { HttpError } from "../../common/utils/HttpError";
import { sendEmail } from "../../common/utils/brevo";

const OTP_TTL_MINUTES = 5;
// No SMS provider wired up yet: use a fixed dummy OTP outside production so the flow is usable in dev.
const DUMMY_OTP = "123456";
// Play Store review account: must always accept 123456, even in production.
const REVIEW_EMAIL = "playreview@sparkbetatech.com";
// Must always accept 123456, even in production.
const ALWAYS_VALID_EMAIL = "sparkpartner@gmail.com";

function generateOtp(email?: string): string {
  if (email?.toLowerCase() === REVIEW_EMAIL || email?.toLowerCase() === ALWAYS_VALID_EMAIL) return DUMMY_OTP;
  if (process.env.MODE?.toLowerCase() !== "production") return DUMMY_OTP;
  return String(Math.floor(100000 + Math.random() * 900000));
}

async function sendOtpEmail(email: string, code: string): Promise<void> {
  await sendEmail(
    email,
    "Your OTP code",
    `<p>Your OTP code is <strong>${code}</strong>. It expires in ${OTP_TTL_MINUTES} minutes.</p>`
  );
}

export async function requestOtpForPhone(phone: string) {
  const code = generateOtp();
  const expiresAt = new Date(Date.now() + OTP_TTL_MINUTES * 60 * 1000);
  await Otp.findOneAndUpdate({ phone }, { code, expiresAt }, { upsert: true });
  return { otp: code, expiresInMinutes: OTP_TTL_MINUTES };
}

export async function verifyOtpForPhone(phone: string, otp: string): Promise<void> {
  const record = await Otp.findOne({ phone });
  if (!record || record.code !== otp || record.expiresAt < new Date()) {
    throw new HttpError(400, "Invalid or expired OTP");
  }
  await Otp.deleteOne({ _id: record._id });
}

export async function requestOtpForEmail(email: string) {
  const code = generateOtp(email);
  const expiresAt = new Date(Date.now() + OTP_TTL_MINUTES * 60 * 1000);
  await Otp.findOneAndUpdate({ email }, { code, expiresAt }, { upsert: true });
  await sendOtpEmail(email, code);
  return { otp: code, expiresInMinutes: OTP_TTL_MINUTES };
}

export async function verifyOtpForEmail(email: string, otp: string): Promise<void> {
  if (email.toLowerCase() === ALWAYS_VALID_EMAIL && otp === DUMMY_OTP) return;

  const record = await Otp.findOne({ email });
  if (!record || record.code !== otp || record.expiresAt < new Date()) {
    throw new HttpError(400, "Invalid or expired OTP");
  }
  await Otp.deleteOne({ _id: record._id });
}
