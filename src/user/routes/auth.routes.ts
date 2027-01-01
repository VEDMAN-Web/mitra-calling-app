import { Router } from "express";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { createGuest, /* requestOtp, verifyOtp, */ requestEmailOtp, resendEmailOtp, verifyEmailOtp, logout } from "../controllers/auth.controller";
import {
  adminLogin,
  adminEnter,
  changeAdminPassword,
  requestAdminPasswordResetOtp,
  verifyAdminPasswordResetOtp,
  resetAdminPassword,
} from "../../admin/controllers/auth.controller";
import { requireAuth, requireAdmin } from "../../common/middleware/auth";

const router = Router();

/**
 * @openapi
 * /auth/guest:
 *   post:
 *     summary: Quick login - guest account (persistent per deviceId)
 *     description: >
 *       Returns the existing guest account if a matching `deviceId` already exists (keeping the same `_id`, `name`,
 *       `diamondBalance`, `freeCallsUsed`, favorites and history). Otherwise creates a new guest account.
 *       If `deviceId` is omitted (older app builds), creates a brand-new guest account as before.
 *     tags: [Auth]
 *     security: []
 *     requestBody:
 *       required: false
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               deviceId:
 *                 type: string
 *                 minLength: 8
 *                 maxLength: 128
 *                 description: Persistent device identifier (Android ANDROID_ID / iOS Keychain UUID).
 *                 example: "a1b2c3d4e5f67890"
 *     responses:
 *       200:
 *         description: Existing guest account restored for this deviceId
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 token: { type: string }
 *                 user: { $ref: '#/components/schemas/User' }
 *                 isNewUser: { type: boolean, example: false }
 *       201:
 *         description: New guest account created
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 token: { type: string }
 *                 user: { $ref: '#/components/schemas/User' }
 *                 isNewUser: { type: boolean, example: true }
 *       409:
 *         description: deviceId is already linked to a non-guest registered account
 */
router.post("/guest", asyncHandler(createGuest));

// Phone OTP login disabled in favor of email OTP login below.
// /**
//  * @openapi
//  * /auth/otp/request:
//  *   post:
//  *     summary: Request an OTP for phone login (More login options)
//  *     description: Generates an OTP for the given phone number. No SMS provider is wired up yet, so the OTP is returned directly in the response for testing.
//  *     tags: [Auth]
//  *     security: []
//  *     requestBody:
//  *       required: true
//  *       content:
//  *         application/json:
//  *           schema:
//  *             type: object
//  *             required: [phone]
//  *             properties:
//  *               phone: { type: string, example: "+919876543210" }
//  *     responses:
//  *       200:
//  *         description: OTP generated (returned directly since no SMS provider is wired up yet)
//  */
// router.post("/otp/request", asyncHandler(requestOtp));

// /**
//  * @openapi
//  * /auth/otp/verify:
//  *   post:
//  *     summary: Verify OTP and log in (creates the user on first login)
//  *     description: Verifies the OTP for a phone number and returns a JWT, creating the user account on the first successful verification for that number.
//  *     tags: [Auth]
//  *     security: []
//  *     requestBody:
//  *       required: true
//  *       content:
//  *         application/json:
//  *           schema:
//  *             type: object
//  *             required: [phone, otp]
//  *             properties:
//  *               phone: { type: string }
//  *               otp: { type: string }
//  *     responses:
//  *       200:
//  *         description: Logged in
//  *         content:
//  *           application/json:
//  *             schema:
//  *               type: object
//  *               properties:
//  *                 token: { type: string }
//  *                 user: { $ref: '#/components/schemas/User' }
//  *                 isNewUser: { type: boolean }
//  *       400:
//  *         description: Invalid or expired OTP
//  */
// router.post("/otp/verify", asyncHandler(verifyOtp));

/**
 * @openapi
 * /auth/email/otp/request:
 *   post:
 *     summary: Request an OTP for email login (More login options)
 *     description: Generates an OTP for the given email address. No email provider is wired up yet, so a fixed dummy OTP (123456) is used for every email - it is not returned in the response.
 *     tags: [Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email]
 *             properties:
 *               email: { type: string, example: "someone@gmail.com", description: "Email address to send the login OTP to" }
 *     responses:
 *       200:
 *         description: OTP generated
 *       400:
 *         description: Invalid email
 */
router.post("/email/otp/request", asyncHandler(requestEmailOtp));

/**
 * @openapi
 * /auth/email/otp/resend:
 *   post:
 *     summary: Resend an OTP for email login
 *     description: Generates a fresh OTP for the given email address, replacing any previously issued one. No email provider is wired up yet, so a fixed dummy OTP (123456) is used for every email - it is not returned in the response.
 *     tags: [Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email]
 *             properties:
 *               email: { type: string, example: "someone@gmail.com", description: "Email address to resend the login OTP to" }
 *     responses:
 *       200:
 *         description: OTP resent
 *       400:
 *         description: Invalid email
 */
router.post("/email/otp/resend", asyncHandler(resendEmailOtp));

/**
 * @openapi
 * /auth/email/otp/verify:
 *   post:
 *     summary: Verify email OTP and log in (creates the user on first login)
 *     description: Verifies the OTP for an email address and returns a JWT, creating the user account on the first successful verification for that email.
 *     tags: [Auth]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email, otp]
 *             properties:
 *               email: { type: string, example: "someone@gmail.com", description: "Email address that requested the OTP" }
 *               otp: { type: string, example: "123456", description: "The OTP sent to the email (always 123456 for now since no email provider is wired up)" }
 *               deviceId: { type: string, minLength: 8, maxLength: 128, description: "Optional persistent device identifier to enforce the per-device 3 free calls limit across guest and email accounts" }
 *     responses:
 *       200:
 *         description: Logged in
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 token: { type: string }
 *                 user: { $ref: '#/components/schemas/User' }
 *                 isNewUser: { type: boolean }
 *       400:
 *         description: Invalid or expired OTP
 */
router.post("/email/otp/verify", asyncHandler(verifyEmailOtp));

/**
 * @openapi
 * /auth/logout:
 *   post:
 *     summary: Log out
 *     description: Invalidates the bearer token used in this request so it can no longer be used for authentication.
 *     tags: [Auth]
 *     responses:
 *       200:
 *         description: Logged out
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 message: { type: string }
 *       401:
 *         description: Invalid or expired token
 */
router.post("/logout", requireAuth, asyncHandler(logout));

/**
 * @openapi
 * /auth/admin/login:
 *   post:
 *     summary: Admin login
 *     description: Logs in against the Admin collection (seeded on first run from the ADMIN_EMAIL/ADMIN_PASSWORD env vars) and returns a JWT with the admin role, used as a bearer token on /admin/* endpoints.
 *     tags: [Admin]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email, password]
 *             properties:
 *               email: { type: string, example: "admin@mitra.app" }
 *               password: { type: string, example: "changeme" }
 *     responses:
 *       200:
 *         description: Logged in
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 token: { type: string }
 *       401:
 *         description: Invalid admin credentials
 */
router.post("/admin/login", asyncHandler(adminLogin));
router.post("/admin/enter", asyncHandler(adminEnter));

/**
 * @openapi
 * /auth/admin/change-password:
 *   post:
 *     summary: Admin change password
 *     description: Changes the logged-in admin's password. Requires the current password and an admin bearer token.
 *     tags: [Admin]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [currentPassword, newPassword]
 *             properties:
 *               currentPassword: { type: string }
 *               newPassword: { type: string, minLength: 6 }
 *     responses:
 *       200:
 *         description: Password changed
 *       401:
 *         description: Current password is incorrect, or invalid/expired token
 */
router.post("/admin/change-password", requireAdmin, asyncHandler(changeAdminPassword));

/**
 * @openapi
 * /auth/admin/forgot-password/request:
 *   post:
 *     summary: Admin forgot password - request OTP
 *     description: Sends an email OTP to a registered admin's email to start the password reset flow.
 *     tags: [Admin]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email]
 *             properties:
 *               email: { type: string, example: "admin@mitra.app" }
 *     responses:
 *       200:
 *         description: OTP sent
 *       404:
 *         description: No admin account found for this email
 */
router.post("/admin/forgot-password/request", asyncHandler(requestAdminPasswordResetOtp));

/**
 * @openapi
 * /auth/admin/forgot-password/verify-otp:
 *   post:
 *     summary: Admin forgot password - verify OTP
 *     description: Verifies the OTP sent to the admin's email and returns a short-lived reset token to use with /auth/admin/forgot-password/reset.
 *     tags: [Admin]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [email, otp]
 *             properties:
 *               email: { type: string }
 *               otp: { type: string }
 *     responses:
 *       200:
 *         description: OTP verified, reset token issued
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 resetToken: { type: string }
 *       400:
 *         description: Invalid or expired OTP
 *       404:
 *         description: No admin account found for this email
 */
router.post("/admin/forgot-password/verify-otp", asyncHandler(verifyAdminPasswordResetOtp));

/**
 * @openapi
 * /auth/admin/forgot-password/reset:
 *   post:
 *     summary: Admin forgot password - set new password
 *     description: Sets a new password for the admin using the reset token issued by /auth/admin/forgot-password/verify-otp.
 *     tags: [Admin]
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [resetToken, newPassword]
 *             properties:
 *               resetToken: { type: string }
 *               newPassword: { type: string, minLength: 6 }
 *     responses:
 *       200:
 *         description: Password reset
 *       400:
 *         description: Invalid or expired reset token
 */
router.post("/admin/forgot-password/reset", asyncHandler(resetAdminPassword));

export default router;
