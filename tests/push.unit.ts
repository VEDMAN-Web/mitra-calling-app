// Unit-style checks for OneSignal push. No server needed. Run with: npx tsx tests/push.unit.ts
import assert from "assert";
import { sendPushToPartner, sendPushToUser } from "../src/common/utils/onesignal";

const PARTNER_ID = "6b0d3a589d9fd76731f5030a";
const USER_ID = "6b130e956b0167e0e66f24ca";
const FAKE_KEY = "test-rest-key-do-not-log";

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

const realFetch = globalThis.fetch;
const realError = console.error;
const realLog = console.log;

function stubFetch(handler: (url: string, init: RequestInit) => Promise<Response>): { calls: { url: string; init: RequestInit }[] } {
  const calls: { url: string; init: RequestInit }[] = [];
  globalThis.fetch = (async (input: unknown, init?: RequestInit) => {
    calls.push({ url: String(input), init: init ?? {} });
    return handler(String(input), init ?? {});
  }) as typeof fetch;
  return { calls };
}

function captureConsole(): string[] {
  const lines: string[] = [];
  console.error = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  console.log = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  return lines;
}

function restore(): void {
  globalThis.fetch = realFetch;
  console.error = realError;
  console.log = realLog;
}

async function main(): Promise<void> {
  await check("push is skipped and nothing throws when ONESIGNAL_* is unset", async () => {
    delete process.env.ONESIGNAL_APP_ID;
    delete process.env.ONESIGNAL_REST_API_KEY;
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
      assert.strictEqual(stub.calls.length, 0, "fetch must not be called");
    } finally {
      restore();
    }
  });

  await check("request targets the partner by external_id, with the right headers", async () => {
    process.env.ONESIGNAL_APP_ID = "test-app-id";
    process.env.ONESIGNAL_REST_API_KEY = FAKE_KEY;
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToPartner(PARTNER_ID, { title: "Incoming call", body: "Asha is calling", highPriority: true, data: { type: "call_incoming" } });
      assert.strictEqual(stub.calls.length, 1);
      const { url, init } = stub.calls[0];
      assert.strictEqual(url, "https://api.onesignal.com/notifications");
      assert.strictEqual((init.headers as Record<string, string>).Authorization, `Key ${FAKE_KEY}`);
      const body = JSON.parse(String(init.body));
      assert.deepStrictEqual(body.include_aliases.external_id, [PARTNER_ID]);
      assert.strictEqual(body.target_channel, "push");
      assert.strictEqual(body.headings.en, "Incoming call");
      assert.strictEqual(body.contents.en, "Asha is calling");
      assert.strictEqual(body.priority, 10);
    } finally {
      restore();
    }
  });

  await check("the REST API key is never logged, even when the request fails", async () => {
    process.env.ONESIGNAL_APP_ID = "test-app-id";
    process.env.ONESIGNAL_REST_API_KEY = FAKE_KEY;
    stubFetch(async () => new Response("{\"errors\":[\"bad\"]}", { status: 400 }));
    const lines = captureConsole();
    try {
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
    } finally {
      restore();
    }
    assert.ok(!lines.some((l) => l.includes(FAKE_KEY)), "API key appeared in logs");
  });

  await check("a network error is logged and does not throw", async () => {
    process.env.ONESIGNAL_APP_ID = "test-app-id";
    process.env.ONESIGNAL_REST_API_KEY = FAKE_KEY;
    stubFetch(async () => {
      throw new Error("socket hang up");
    });
    captureConsole();
    try {
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
    } finally {
      restore();
    }
  });

  function clearEnv(): void {
    for (const k of ["ONESIGNAL_APP_ID", "ONESIGNAL_REST_API_KEY", "ONESIGNAL_PARTNER_APP_ID", "ONESIGNAL_PARTNER_REST_API_KEY", "ONESIGNAL_USER_APP_ID", "ONESIGNAL_USER_REST_API_KEY"]) delete process.env[k];
  }

  await check("partner push uses ONESIGNAL_PARTNER_*, user push uses ONESIGNAL_USER_*, each with its own key", async () => {
    clearEnv();
    process.env.ONESIGNAL_PARTNER_APP_ID = "partner-app-id";
    process.env.ONESIGNAL_PARTNER_REST_API_KEY = "partner-key";
    process.env.ONESIGNAL_USER_APP_ID = "user-app-id";
    process.env.ONESIGNAL_USER_REST_API_KEY = "user-key";
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToUser(USER_ID, { title: "Asha", body: "Hi", data: { type: "message", conversationId: "c1" } });
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
      assert.strictEqual(stub.calls.length, 2);
      const userBody = JSON.parse(String(stub.calls[0].init.body));
      assert.strictEqual(userBody.app_id, "user-app-id");
      assert.deepStrictEqual(userBody.include_aliases.external_id, [USER_ID]);
      assert.strictEqual(userBody.data.conversationId, "c1");
      assert.strictEqual((stub.calls[0].init.headers as Record<string, string>).Authorization, "Key user-key");
      assert.strictEqual(JSON.parse(String(stub.calls[1].init.body)).app_id, "partner-app-id");
      assert.strictEqual((stub.calls[1].init.headers as Record<string, string>).Authorization, "Key partner-key");
    } finally {
      restore();
    }
  });

  await check("the old ONESIGNAL_APP_ID / ONESIGNAL_REST_API_KEY names still work for partner push", async () => {
    clearEnv();
    process.env.ONESIGNAL_APP_ID = "legacy-app-id";
    process.env.ONESIGNAL_REST_API_KEY = "legacy-key";
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
      assert.strictEqual(JSON.parse(String(stub.calls[0].init.body)).app_id, "legacy-app-id");
    } finally {
      restore();
    }
  });

  await check("user push is off when only the partner app is configured (no cross-use of credentials)", async () => {
    clearEnv();
    process.env.ONESIGNAL_PARTNER_APP_ID = "partner-app-id";
    process.env.ONESIGNAL_PARTNER_REST_API_KEY = "partner-key";
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToUser(USER_ID, { title: "t", body: "b" });
      assert.strictEqual(stub.calls.length, 0);
    } finally {
      restore();
    }
  });

  await check("a half-set pair skips push instead of mixing two apps' credentials", async () => {
    clearEnv();
    process.env.ONESIGNAL_APP_ID = "legacy-app-id";
    process.env.ONESIGNAL_REST_API_KEY = "legacy-key";
    process.env.ONESIGNAL_PARTNER_APP_ID = "partner-app-id"; // key missing
    process.env.ONESIGNAL_USER_APP_ID = "user-app-id"; // key missing
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToPartner(PARTNER_ID, { title: "t", body: "b" });
      await sendPushToUser(USER_ID, { title: "t", body: "b" });
      assert.strictEqual(stub.calls.length, 0, "must not call OneSignal with a mismatched key");
    } finally {
      restore();
    }
  });

  await check("channel and sounds are sent only when given, and priority 10 for high priority", async () => {
    clearEnv();
    process.env.ONESIGNAL_USER_APP_ID = "user-app-id";
    process.env.ONESIGNAL_USER_REST_API_KEY = "user-key";
    const stub = stubFetch(async () => new Response("{}", { status: 200 }));
    try {
      await sendPushToUser(USER_ID, { title: "t", body: "b", highPriority: true, androidChannelId: "partner_messages_v2", androidSound: "message_tone", iosSound: "message_tone.wav" });
      await sendPushToUser(USER_ID, { title: "t", body: "b" });
      const withSound = JSON.parse(String(stub.calls[0].init.body));
      assert.strictEqual(withSound.existing_android_channel_id, "partner_messages_v2");
      assert.ok(!("android_channel_id" in withSound), "android_channel_id would be rejected for an app-made channel");
      assert.strictEqual(withSound.android_sound, "message_tone");
      assert.strictEqual(withSound.ios_sound, "message_tone.wav");
      assert.strictEqual(withSound.priority, 10);
      const plain = JSON.parse(String(stub.calls[1].init.body));
      assert.ok(!("existing_android_channel_id" in plain) && !("android_sound" in plain) && !("ios_sound" in plain));
    } finally {
      restore();
    }
  });

  clearEnv();
  const passed = results.filter(Boolean).length;
  console.log(`\n${passed}/${results.length} push checks passed`);
  process.exit(results.every(Boolean) ? 0 : 1);
}

main();
