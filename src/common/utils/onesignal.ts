// Push notifications through OneSignal.
//
// Partner app (Flutter): after the partner logs in, call OneSignal.login(<partner _id>) so that the
// push reaches her device. The backend targets her with include_aliases.external_id = [<partner _id>].
//
// Optional configuration: ONESIGNAL_APP_ID and ONESIGNAL_REST_API_KEY. If either is missing, push is
// turned off and nothing else breaks. Never log the REST API key.

const ONESIGNAL_URL = "https://api.onesignal.com/notifications";
const PUSH_TIMEOUT_MS = 5000;

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, unknown>;
  highPriority?: boolean;
}

export function pushConfigured(): boolean {
  return Boolean(process.env.ONESIGNAL_APP_ID && process.env.ONESIGNAL_REST_API_KEY);
}

// Called once at startup.
export function logPushStatus(): void {
  console.log(pushConfigured() ? "OneSignal push enabled" : "OneSignal not configured, push disabled");
}

// Never throws. A failed push is logged and the caller carries on.
export async function sendPushToPartner(partnerId: string, payload: PushPayload): Promise<void> {
  if (!pushConfigured()) return;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), PUSH_TIMEOUT_MS);
  try {
    const response = await fetch(ONESIGNAL_URL, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        Authorization: `Key ${process.env.ONESIGNAL_REST_API_KEY}`,
      },
      body: JSON.stringify({
        app_id: process.env.ONESIGNAL_APP_ID,
        target_channel: "push",
        include_aliases: { external_id: [partnerId] },
        headings: { en: payload.title },
        contents: { en: payload.body },
        data: payload.data ?? {},
        priority: payload.highPriority ? 10 : 5,
      }),
      signal: controller.signal,
    });
    if (!response.ok) {
      console.error(`OneSignal: push failed with status ${response.status}`);
    }
  } catch (err) {
    console.error("OneSignal: push request failed", (err as Error).message);
  } finally {
    clearTimeout(timer);
  }
}
