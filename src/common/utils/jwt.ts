import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET || "dev_secret_change_me";
const JWT_EXPIRES_IN = process.env.JWT_EXPIRES_IN || "30d";

export type ActorRole = "user" | "partner" | "admin";

export interface TokenPayload {
  sub: string;
  role: ActorRole;
}

export function signToken(id: string, role: ActorRole): string {
  return jwt.sign({ sub: id, role }, JWT_SECRET, { expiresIn: JWT_EXPIRES_IN } as jwt.SignOptions);
}

export function verifyToken(token: string): TokenPayload {
  return jwt.verify(token, JWT_SECRET) as TokenPayload;
}

export function getTokenExpiry(token: string): Date {
  const decoded = jwt.decode(token) as { exp: number };
  return new Date(decoded.exp * 1000);
}

interface ResetTokenPayload {
  sub: string;
  purpose: "admin_password_reset";
}

export function signAdminPasswordResetToken(adminId: string): string {
  return jwt.sign({ sub: adminId, purpose: "admin_password_reset" }, JWT_SECRET, { expiresIn: "15m" });
}

export function verifyAdminPasswordResetToken(token: string): string {
  const payload = jwt.verify(token, JWT_SECRET) as ResetTokenPayload;
  if (payload.purpose !== "admin_password_reset") throw new Error("Invalid reset token");
  return payload.sub;
}
