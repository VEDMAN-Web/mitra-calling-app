// Push notifications through OneSignal.
//
// Partner app (Flutter): after the partner logs in, call OneSignal.login(<partner _id>) so that the
// push reaches her device. The backend targets her with include_aliases.external_id = [<partner _id>].
// User app (Flutter): same, with OneSignal.login(<user _id>).
//
// Optional configuration. The partner app and the user app each have their own OneSignal app:
//   ONESIGNAL_PARTNER_APP_ID, ONESIGNAL_PARTNER_REST_API_KEY: the partner app's OneSignal app.
//   ONESIGNAL_USER_APP_ID, ONESIGNAL_USER_REST_API_KEY: the user app's OneSignal app.
// Set both values of a pair or neither. If a pair is missing, push to that side is turned off and nothing else
// breaks. The old names ONESIGNAL_APP_ID and ONESIGNAL_REST_API_KEY still work for the partner app.
// Never log a REST API key.

const ONESIGNAL_URL = "https://api.onesignal.com/notifications";
const PUSH_TIMEOUT_MS = 5000;

export type PushAudience = "partner" | "user";

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, unknown>;
  highPriority?: boolean;
  // Optional, only sent when set. The channel and the sound files must already exist inside the app.
  // androidChannelId is a channel the app created itself, so it goes out as existing_android_channel_id
  // (OneSignal's android_channel_id only knows channels made in the OneSignal dashboard and rejects others with 400).
  androidChannelId?: string;
  androidSound?: string;
  iosSound?: string;
}

interface PushCredentials {
  appId: string;
  apiKey: string;
}

function pairFrom(appIdName: string, apiKeyName: string): PushCredentials | null {
  const appId = process.env[appIdName];
  const apiKey = process.env[apiKeyName];
  return appId && apiKey ? { appId, apiKey } : null;
}

function credentialsFor(audience: PushAudience): PushCredentials | null {
  if (audience === "user") return pairFrom("ONESIGNAL_USER_APP_ID", "ONESIGNAL_USER_REST_API_KEY");
  // A half-set new pair means "not configured": never pair one app's id with another app's key.
  if (process.env.ONESIGNAL_PARTNER_APP_ID || process.env.ONESIGNAL_PARTNER_REST_API_KEY) {
    return pairFrom("ONESIGNAL_PARTNER_APP_ID", "ONESIGNAL_PARTNER_REST_API_KEY");
  }
  return pairFrom("ONESIGNAL_APP_ID", "ONESIGNAL_REST_API_KEY");
}

export function pushConfigured(audience: PushAudience = "partner"): boolean {
  return credentialsFor(audience) !== null;
}

// Called once at startup.
export function logPushStatus(): void {
  console.log(pushConfigured("partner") ? "OneSignal push enabled for partners" : "OneSignal not configured, partner push disabled");
  console.log(pushConfigured("user") ? "OneSignal push enabled for users" : "OneSignal not configured for users, user push disabled");
}

async function sendPush(audience: PushAudience, externalId: string, payload: PushPayload): Promise<void> {
  const credentials = credentialsFor(audience);
  if (!credentials) return;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), PUSH_TIMEOUT_MS);
  try {
    const response = await fetch(ONESIGNAL_URL, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        Authorization: `Key ${credentials.apiKey}`,
      },
      body: JSON.stringify({
        app_id: credentials.appId,
        target_channel: "push",
        include_aliases: { external_id: [externalId] },
        headings: { en: payload.title },
        contents: { en: payload.body },
        data: payload.data ?? {},
        priority: payload.highPriority ? 10 : 5,
        ...(payload.androidChannelId ? { existing_android_channel_id: payload.androidChannelId } : {}),
        ...(payload.androidSound ? { android_sound: payload.androidSound } : {}),
        ...(payload.iosSound ? { ios_sound: payload.iosSound } : {}),
      }),
      signal: controller.signal,
    });
    if (!response.ok) {
      // OneSignal explains the reason in the response body (for example an unsubscribed user or a wrong app id).
      // The body never contains our REST API key, so it is safe to log a short piece of it.
      const reason = await response.text().then((text) => text.slice(0, 300)).catch(() => "");
      console.error(`OneSignal: ${audience} push failed with status ${response.status}${reason ? `: ${reason}` : ""}`);
    }
  } catch (err) {
    console.error(`OneSignal: ${audience} push request failed`, (err as Error).message);
  } finally {
    clearTimeout(timer);
  }
}

// Never throws. A failed push is logged and the caller carries on.
export function sendPushToPartner(partnerId: string, payload: PushPayload): Promise<void> {
  return sendPush("partner", partnerId, payload);
}

// Never throws. A failed push is logged and the caller carries on.
export function sendPushToUser(userId: string, payload: PushPayload): Promise<void> {
  return sendPush("user", userId, payload);
}
