import { Request, Response } from "express";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { signToken, getTokenExpiry } from "../../common/utils/jwt";
import { HttpError } from "../../common/utils/HttpError";
import { requestOtpForPhone, verifyOtpForPhone, requestOtpForEmail, verifyOtpForEmail } from "../../shared/services/otp.service";
import { blacklistToken } from "../../shared/services/tokenBlacklist.service";
import {
  getDeviceTrialForNewUser,
  normalizeDeviceId,
  syncUserDeviceFreeTrial,
} from "../../shared/services/deviceFreeTrial.service";

const SIGNUP_BONUS_DIAMONDS = 0;
const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

async function grantSignupBonus(userId: string) {
  const user = await User.findById(userId);
  if (!user) return;
  await Transaction.create({
    userId: user._id,
    type: "signup_bonus",
    amount: user.diamondBalance,
    balanceAfter: user.diamondBalance,
  });
}

export async function createGuest(req: Request, res: Response) {
  const rawDeviceId = (req.body as { deviceId?: unknown } | undefined)?.deviceId;
  const deviceId = normalizeDeviceId(rawDeviceId);

  console.log(
    `Auth: POST /auth/guest rawDeviceId=${rawDeviceId === undefined ? "<missing>" : JSON.stringify(rawDeviceId)} normalized=${deviceId ?? "<invalid/none>"}`
  );

  if (deviceId) {
    const existing = await User.findOne({ deviceId, isGuest: true });
    if (existing) {
      await syncUserDeviceFreeTrial(existing, deviceId);
      const token = signToken(String(existing._id), "user");
      console.log(
        `Auth: guest RESTORED (200) userId=${existing._id} name="${existing.name}" diamonds=${existing.diamondBalance} deviceId=${deviceId}`
      );
      res.json({ token, user: existing, isNewUser: false });
      return;
    }
  }

  const trial = await getDeviceTrialForNewUser(deviceId);
  const guestNumber = Math.floor(1000 + Math.random() * 9000);
  let user;
  try {
    user = await User.create({
      isGuest: true,
      ...(deviceId && { deviceId, lastDeviceId: deviceId }),
      name: `Guest explorer ${guestNumber}`,
      diamondBalance: SIGNUP_BONUS_DIAMONDS,
      freeCallAvailable: trial.freeCallAvailable,
      freeCallsUsed: trial.freeCallsUsed,
    });
  } catch (err) {
    if (deviceId && (err as { code?: number }).code === 11000) {
      const existing = await User.findOne({ deviceId, isGuest: true });
      if (existing) {
        await syncUserDeviceFreeTrial(existing, deviceId);
        const token = signToken(String(existing._id), "user");
        console.log(
          `Auth: guest RESTORED after 11000 race (200) userId=${existing._id} name="${existing.name}" diamonds=${existing.diamondBalance} deviceId=${deviceId}`
        );
        res.json({ token, user: existing, isNewUser: false });
        return;
      }
      console.warn(`Auth: guest 409 conflict deviceId=${deviceId} belongs to a non-guest account`);
      throw new HttpError(409, "This device is already linked to a registered account. Please log in.");
    }
    throw err;
  }

  await grantSignupBonus(String(user._id));

  const token = signToken(String(user._id), "user");
  console.log(
    `Auth: guest CREATED (201) userId=${user._id} name="${user.name}" diamonds=${user.diamondBalance} deviceId=${deviceId ?? "<none>"}`
  );
  res.status(201).json({ token, user, isNewUser: true });
}

export async function requestOtp(req: Request, res: Response) {
  const { phone } = req.body as { phone?: string };
  if (!phone || typeof phone !== "string") {
    throw new HttpError(400, "phone is required");
  }

  // No SMS provider wired up yet: return the OTP directly so the flow is usable in dev.
  const { otp, expiresInMinutes } = await requestOtpForPhone(phone);
  res.json({ message: "OTP generated", phone, otp, expiresInMinutes });
}

export async function verifyOtp(req: Request, res: Response) {
  const { phone, otp, deviceId: rawDeviceId } = req.body as { phone?: string; otp?: string; deviceId?: unknown };
  if (!phone || !otp) {
    throw new HttpError(400, "phone and otp are required");
  }

  await verifyOtpForPhone(phone, otp);
  const deviceId = normalizeDeviceId(rawDeviceId);

  let user = await User.findOne({ phone });
  let isNewUser = false;
  if (!user) {
    const trial = await getDeviceTrialForNewUser(deviceId);
    user = await User.create({
      isGuest: false,
      phone,
      ...(deviceId && { lastDeviceId: deviceId }),
      name: `User ${phone.slice(-4)}`,
      diamondBalance: SIGNUP_BONUS_DIAMONDS,
      freeCallAvailable: trial.freeCallAvailable,
      freeCallsUsed: trial.freeCallsUsed,
    });
    isNewUser = true;
  } else {
    await syncUserDeviceFreeTrial(user, deviceId);
  }
  if (isNewUser) {
    await grantSignupBonus(String(user._id));
  }

  const token = signToken(String(user._id), "user");
  res.json({ token, user, isNewUser });
}

export async function requestEmailOtp(req: Request, res: Response) {
  const { email } = req.body as { email?: string };
  if (!email || typeof email !== "string" || !EMAIL_REGEX.test(email)) {
    console.warn(`Auth: POST /auth/email/otp/request rejected (400) invalid email=${JSON.stringify(email)}`);
    throw new HttpError(400, "A valid email is required");
  }

  const normalizedEmail = email.toLowerCase();
  console.log(`Auth: POST /auth/email/otp/request email=${normalizedEmail}`);
  const { expiresInMinutes } = await requestOtpForEmail(normalizedEmail);
  console.log(`Auth: email OTP sent email=${normalizedEmail} expiresInMinutes=${expiresInMinutes}`);
  res.json({ message: "OTP generated", email: normalizedEmail, expiresInMinutes });
}

export async function resendEmailOtp(req: Request, res: Response) {
  const { email } = req.body as { email?: string };
  if (!email || typeof email !== "string" || !EMAIL_REGEX.test(email)) {
    console.warn(`Auth: POST /auth/email/otp/resend rejected (400) invalid email=${JSON.stringify(email)}`);
    throw new HttpError(400, "A valid email is required");
  }

  const normalizedEmail = email.toLowerCase();
  console.log(`Auth: POST /auth/email/otp/resend email=${normalizedEmail}`);
  const { expiresInMinutes } = await requestOtpForEmail(normalizedEmail);
  console.log(`Auth: email OTP resent email=${normalizedEmail} expiresInMinutes=${expiresInMinutes}`);
  res.json({ message: "OTP resent", email: normalizedEmail, expiresInMinutes });
}

export async function verifyEmailOtp(req: Request, res: Response) {
  const { email, otp, deviceId: rawDeviceId } = req.body as { email?: string; otp?: string; deviceId?: unknown };
  if (!email || !otp || !EMAIL_REGEX.test(email)) {
    console.warn(`Auth: POST /auth/email/otp/verify rejected (400) missing/invalid email=${JSON.stringify(email)} hasOtp=${Boolean(otp)}`);
    throw new HttpError(400, "A valid email and otp are required");
  }

  const normalizedEmail = email.toLowerCase();
  const deviceId = normalizeDeviceId(rawDeviceId);
  console.log(`Auth: POST /auth/email/otp/verify email=${normalizedEmail} deviceId=${deviceId ?? "<none>"}`);
  try {
    await verifyOtpForEmail(normalizedEmail, otp);
  } catch (err) {
    const reason = err instanceof Error ? err.message : String(err);
    console.warn(`Auth: email OTP verify FAILED email=${normalizedEmail} -> ${reason}`);
    throw err;
  }

  let user = await User.findOne({ email: normalizedEmail });
  let isNewUser = false;
  if (!user) {
    const trial = await getDeviceTrialForNewUser(deviceId);
    user = await User.create({
      isGuest: false,
      email: normalizedEmail,
      ...(deviceId && { lastDeviceId: deviceId }),
      name: `User ${normalizedEmail.split("@")[0]}`,
      diamondBalance: SIGNUP_BONUS_DIAMONDS,
      freeCallAvailable: trial.freeCallAvailable,
      freeCallsUsed: trial.freeCallsUsed,
    });
    isNewUser = true;
  } else {
    await syncUserDeviceFreeTrial(user, deviceId);
  }
  if (isNewUser) {
    await grantSignupBonus(String(user._id));
  }

  const token = signToken(String(user._id), "user");
  console.log(
    `Auth: email login SUCCESS (200) userId=${user._id} name="${user.name}" email=${normalizedEmail} isNewUser=${isNewUser} diamonds=${user.diamondBalance}`
  );
  res.json({ token, user, isNewUser });
}

export async function logout(req: Request, res: Response) {
  const token = req.token!;
  await blacklistToken(token, getTokenExpiry(token));

  console.log(`Auth: logout role=${req.actor?.role ?? "<unknown>"} id=${req.actor?.id ?? "<unknown>"} (guest account preserved)`);
  // Do NOT delete guest accounts on logout: keeps paid diamonds, balances, history,
  // and freeCallsUsed intact when the same device returns via POST /auth/guest.
  res.json({ message: "Logged out" });
}
