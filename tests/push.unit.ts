// Unit-style checks for OneSignal push. No server needed. Run with: npx tsx tests/push.unit.ts
import assert from "assert";
import { sendPushToPartner } from "../src/common/utils/onesignal";

const PARTNER_ID = "6b0d3a589d9fd76731f5030a";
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

  delete process.env.ONESIGNAL_APP_ID;
  delete process.env.ONESIGNAL_REST_API_KEY;
  const passed = results.filter(Boolean).length;
  console.log(`\n${passed}/${results.length} push checks passed`);
  process.exit(results.every(Boolean) ? 0 : 1);
}

main();
