// Unit-style checks for "Continue with Google". Uses the local test database from .env.
// Run with: npx tsx tests/google.unit.ts
import "dotenv/config";
import assert from "assert";
import mongoose from "mongoose";
import { googleLogin } from "../src/partner/controllers/googleAuth.controller";
import { setGoogleVerifierForTests } from "../src/common/utils/googleAuth";
import { Partner } from "../src/models/Partner";
import { HttpError } from "../src/common/utils/HttpError";

const results: boolean[] = [];
async function check(name: string, fn: () => Promise<void>): Promise<void> {
  try {
    await fn();
    results.push(true);
    console.log(`PASS ${name}`);
  } catch (err) {
    results.push(false);
    console.log(`FAIL ${name}: ${(err as Error).message}`);
  }
}

async function login(idToken: string): Promise<{ token: string; partner: any; isNewPartner: boolean }> {
  let body: any;
  const res = { json: (value: unknown) => (body = value) } as any;
  await googleLogin({ body: { idToken } } as any, res);
  return body;
}

async function expectHttpError(promise: Promise<unknown>, status: number, message: string): Promise<void> {
  try {
    await promise;
  } catch (err) {
    assert.ok(err instanceof HttpError, "expected an HttpError");
    assert.strictEqual(err.status, status);
    assert.strictEqual(err.message, message);
    return;
  }
  throw new Error("expected the call to fail");
}

async function main(): Promise<void> {
  await mongoose.connect(process.env.MONGODB_URI!);
  const stamp = Date.now();
  const email = `google.partner.${stamp}@test.local`;
  const createdIds: string[] = [];

  setGoogleVerifierForTests(async (idToken) => {
    if (idToken === "invalid") throw new Error("Wrong audience");
    if (idToken === "unverified") {
      return { sub: "google-sub-unverified", email, email_verified: false, name: "Nope" };
    }
    return {
      sub: `google-sub-${stamp}`,
      email: email.toUpperCase(),
      email_verified: true,
      name: "Asha Test",
      picture: "https://example.com/p.jpg",
    };
  });

  try {
    delete process.env.GOOGLE_PARTNER_CLIENT_IDS;
    await check("with GOOGLE_PARTNER_CLIENT_IDS unset, login returns 503", () =>
      expectHttpError(login("valid"), 503, "Google login is not configured")
    );

    process.env.GOOGLE_PARTNER_CLIENT_IDS = "test-android-client, test-web-client";

    let first: { token: string; partner: any; isNewPartner: boolean } | undefined;
    await check("first login creates a VIP partner with the Google email and isNewPartner true", async () => {
      first = await login("valid");
      createdIds.push(String(first.partner._id));
      assert.strictEqual(first.isNewPartner, true);
      assert.strictEqual(first.partner.isVip, true);
      assert.strictEqual(first.partner.isGuest, false);
      assert.strictEqual(first.partner.email, email);
      assert.strictEqual(typeof first.token, "string");
    });

    await check("second login returns the same partner with isNewPartner false", async () => {
      const second = await login("valid");
      assert.strictEqual(String(second.partner._id), String(first!.partner._id));
      assert.strictEqual(second.isNewPartner, false);
    });

    await check("an invalid Google token gives 401", () => expectHttpError(login("invalid"), 401, "Invalid Google token"));

    await check("an unverified Google email gives 401", () =>
      expectHttpError(login("unverified"), 401, "Google account email is not verified")
    );

    const stored = await Partner.findById(first!.partner._id);
    assert.ok(stored?.googleId, "googleId is stored on the partner");
  } finally {
    setGoogleVerifierForTests();
    for (const id of createdIds) await Partner.deleteOne({ _id: id });
    await mongoose.disconnect();
  }

  const passed = results.filter(Boolean).length;
  console.log(`\n${passed}/${results.length} google checks passed`);
  process.exit(results.every(Boolean) ? 0 : 1);
}

main().catch((err) => {
  console.error("Google unit run failed", err);
  process.exit(1);
});
