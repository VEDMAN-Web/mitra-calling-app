import { OAuth2Client, TokenPayload } from "google-auth-library";

// Optional configuration: GOOGLE_PARTNER_CLIENT_IDS, a comma-separated list of OAuth client IDs
// (Android, iOS, web). If it is missing, Google login returns 503.

export type GoogleVerifier = (idToken: string, audiences: string[]) => Promise<TokenPayload | undefined>;

const defaultVerifier: GoogleVerifier = async (idToken, audiences) => {
  const client = new OAuth2Client();
  const ticket = await client.verifyIdToken({ idToken, audience: audiences });
  return ticket.getPayload();
};

let verifier: GoogleVerifier = defaultVerifier;

// Test seam: replaces the Google verifier. Call with no argument to restore the real one.
export function setGoogleVerifierForTests(fn?: GoogleVerifier): void {
  verifier = fn ?? defaultVerifier;
}

export function googleClientIds(): string[] {
  return (process.env.GOOGLE_PARTNER_CLIENT_IDS ?? "")
    .split(",")
    .map((id) => id.trim())
    .filter(Boolean);
}

export function verifyGoogleIdToken(idToken: string, audiences: string[]): Promise<TokenPayload | undefined> {
  return verifier(idToken, audiences);
}
