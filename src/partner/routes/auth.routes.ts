import { Router } from "express";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { requirePartnerAuth } from "../../common/middleware/auth";
import {
  requestOtp,
  verifyOtp,
  resendOtp,
  requestEmailOtp,
  verifyEmailOtp,
  resendEmailOtp,
  logout,
} from "../controllers/auth.controller";
import { googleLogin } from "../controllers/googleAuth.controller";

const router = Router();

/**
 * @openapi
 * /partners/auth/otp/request:
 *   post:
 *     summary: Request an OTP for partner quick login
 *     description: Generates an OTP for the given partner phone number. No SMS provider is wired up yet, so a fixed dummy OTP (123456) is used for every phone number - it is not returned in the response.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [phone]
 *             properties:
 *               phone: { type: string, example: "+919876543210", description: "Partner's phone number to generate the OTP for." }
 *     responses:
 *       200:
 *         description: OTP generated
 */
router.post("/otp/request", asyncHandler(requestOtp));

/**
 * @openapi
 * /partners/auth/otp/resend:
 *   post:
 *     summary: Resend the OTP for partner contact (phone) login
 *     description: Generates and sends a new OTP for the given partner phone number, replacing any previously generated one. No SMS provider is wired up yet, so a fixed dummy OTP (123456) is used for every phone number - it is not returned in the response.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [phone]
 *             properties:
 *               phone: { type: string, example: "+919876543210", description: "Partner's phone number to generate the OTP for." }
 *     responses:
 *       200:
 *         description: OTP resent
 */
router.post("/otp/resend", asyncHandler(resendOtp));

/**
 * @openapi
 * /partners/auth/otp/verify:
 *   post:
 *     summary: Verify OTP and log in as a partner (creates the partner on first login)
 *     description: Verifies the OTP for a partner phone number and returns a JWT, creating the partner account on the first successful verification for that number.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [phone, otp]
 *             properties:
 *               phone: { type: string, description: "Phone number that received the OTP." }
 *               otp: { type: string, example: "123456", description: "The OTP to verify (always 123456 until a real SMS provider is wired up)." }
 *     responses:
 *       200:
 *         description: Logged in
 */
router.post("/otp/verify", asyncHandler(verifyOtp));

/**
 * @openapi
 * /partners/auth/email/otp/request:
 *   post:
 *     summary: Request an OTP for partner email login
 *     description: Generates an OTP for the given email address. No email provider is wired up yet, so a fixed dummy OTP (123456) is used for every email - it is not returned in the response.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email]
 *             properties:
 *               email: { type: string, example: "partner@gmail.com", description: "Email address to generate the OTP for." }
 *     responses:
 *       200:
 *         description: OTP generated
 *       400:
 *         description: Invalid email
 */
router.post("/email/otp/request", asyncHandler(requestEmailOtp));

/**
 * @openapi
 * /partners/auth/email/otp/resend:
 *   post:
 *     summary: Resend the OTP for partner email login
 *     description: Generates and sends a new OTP for the given email address, replacing any previously generated one. No email provider is wired up yet, so a fixed dummy OTP (123456) is used for every email - it is not returned in the response.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email]
 *             properties:
 *               email: { type: string, example: "partner@gmail.com", description: "Email address to generate the OTP for." }
 *     responses:
 *       200:
 *         description: OTP resent
 *       400:
 *         description: Invalid email
 */
router.post("/email/otp/resend", asyncHandler(resendEmailOtp));

/**
 * @openapi
 * /partners/auth/email/otp/verify:
 *   post:
 *     summary: Verify email OTP and log in as a partner (creates the partner on first login)
 *     description: Verifies the OTP for an email address and returns a JWT, creating the partner account on the first successful verification for that email.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email, otp]
 *             properties:
 *               email: { type: string, example: "partner@gmail.com", description: "Email address that received the OTP." }
 *               otp: { type: string, example: "123456", description: "The OTP to verify (always 123456 until a real email provider is wired up)." }
 *     responses:
 *       200:
 *         description: Logged in
 *       400:
 *         description: Invalid or expired OTP
 */
router.post("/email/otp/verify", asyncHandler(verifyEmailOtp));

/**
 * @openapi
 * /partners/auth/google:
 *   post:
 *     summary: Continue with Google (partner login)
 *     description: Verifies a Google ID token from the Partner app. A new partner is created if none exists yet. An existing partner is matched by googleId, then by email (the googleId is saved). Returns the same shape as the email OTP login. Returns 503 when GOOGLE_PARTNER_CLIENT_IDS is not set.
 *     tags: [Partner Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [idToken]
 *             properties:
 *               idToken: { type: string, description: "Google ID token obtained by the partner app's Google Sign-In SDK." }
 *     responses:
 *       200:
 *         description: Logged in. Body has token, partner and isNewPartner
 *       400:
 *         description: idToken is required
 *       401:
 *         description: Invalid Google token, unverified email, or email linked to another Google account
 *       503:
 *         description: Google login is not configured
 */
router.post("/google", asyncHandler(googleLogin));

/**
 * @openapi
 * /partners/auth/logout:
 *   post:
 *     summary: Log out
 *     description: Ends the partner's online session if she's currently online (same effect as going offline - today's attendance and fixed pay are finalized), then the client discards its JWT. There is no server-side token store, so the JWT itself stays valid until it expires.
 *     tags: [Partner Auth]
 *     responses:
 *       200:
 *         description: Logged out
 */
router.post("/logout", requirePartnerAuth, asyncHandler(logout));

export default router;
