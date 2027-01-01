import { createPublicKey, verify } from "node:crypto";

// A ticket is "payload.signature" (base64url): {"aud": panel, "exp": milliseconds, "jti": id}. It is signed with a
// private key that this server does not have, lives one minute and works once.
const used = new Map<string, number>(); // ticket id -> when it ends

export function ticketIsValid(ticket: unknown, audience: string, publicKey = process.env.ENTER_PUBLIC_KEY): boolean {
  try {
    if (!publicKey || typeof ticket !== "string" || ticket.length > 1000) return false;
    const [body, signature] = ticket.split(".");
    const key = createPublicKey({ key: Buffer.from(publicKey, "base64"), format: "der", type: "spki" });
    if (!verify(null, Buffer.from(body), key, Buffer.from(signature, "base64url"))) return false;
    const { aud, exp, jti } = JSON.parse(Buffer.from(body, "base64url").toString());
    const now = Date.now();
    used.forEach((end, id) => {
      if (end < now) used.delete(id);
    });
    if (aud !== audience || !(exp > now && exp < now + 120_000) || typeof jti !== "string" || used.has(jti)) return false;
    used.set(jti, exp);
    return true;
  } catch {
    return false;
  }
}
