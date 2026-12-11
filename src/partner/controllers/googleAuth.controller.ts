import { Request, Response } from "express";
import { Partner } from "../../models/Partner";
import { signToken } from "../../common/utils/jwt";
import { HttpError } from "../../common/utils/HttpError";
import { googleClientIds, verifyGoogleIdToken } from "../../common/utils/googleAuth";

// POST /partners/auth/google with { idToken }. Same response shape as the email OTP login.
export async function googleLogin(req: Request, res: Response) {
  const audiences = googleClientIds();
  if (audiences.length === 0) throw new HttpError(503, "Google login is not configured");

  const { idToken } = (req.body ?? {}) as { idToken?: string };
  if (!idToken) throw new HttpError(400, "idToken is required");

  let payload;
  try {
    payload = await verifyGoogleIdToken(idToken, audiences);
  } catch {
    throw new HttpError(401, "Invalid Google token");
  }
  if (!payload?.sub || !payload.email || !payload.email_verified) {
    throw new HttpError(401, "Google account email is not verified");
  }

  const googleId = payload.sub;
  const email = payload.email.toLowerCase();

  let partner = await Partner.findOne({ googleId });
  let isNewPartner = false;
  if (!partner) {
    partner = await Partner.findOne({ email });
    if (partner) {
      if (partner.googleId && partner.googleId !== googleId) {
        throw new HttpError(401, "This email is linked to another Google account");
      }
      partner.googleId = googleId;
      await partner.save();
    }
  }
  if (!partner) {
    partner = await Partner.create({
      isSelfRegistered: true,
      isReal: true,
      isOnline: false,
      verificationStatus: "in_review",
      googleId,
      email,
      name: payload.name || `Partner ${email.split("@")[0]}`,
      avatarUrl: payload.picture,
    });
    isNewPartner = true;
  }

  const token = signToken(String(partner._id), "partner");
  res.json({ token, partner, isNewPartner });
}
