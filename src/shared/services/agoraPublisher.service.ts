import * as https from "https";
import * as crypto from "crypto";
import { generatePublisherToken, PUBLISHER_UID } from "../../common/utils/agora";

export interface PublisherSession {
  callId: string;
  cloudPlayerId: string;
  startedAt: Date;
}

// Map keyed by callId. Guards against duplicate publishers.
const activeSessions = new Map<string, PublisherSession>();

function makeAuthHeader(): string {
  const key = process.env.AGORA_CUSTOMER_KEY ?? "";
  const secret = process.env.AGORA_CUSTOMER_SECRET ?? "";
  if (!key || !secret) {
    throw new Error("AGORA_CUSTOMER_KEY and AGORA_CUSTOMER_SECRET must be set");
  }
  return "Basic " + Buffer.from(key + ":" + secret).toString("base64");
}

function getBaseUrl(): string {
  const region = process.env.AGORA_REGION ?? "na";
  const appId = process.env.AGORA_APP_ID ?? "";
  return `https://api.agora.io/${region}/v1/projects/${appId}/cloud-player/players`;
}

/** Make a raw HTTPS request using Node's built-in https module. */
function httpsRequest(
  method: string,
  url: string,
  headers: Record<string, string>,
  body?: string
): Promise<{ status: number; headers: Record<string, string | string[]>; body: string }> {
  return new Promise((resolve, reject) => {
    const parsed = new URL(url);
    const options: https.RequestOptions = {
      hostname: parsed.hostname,
      path: parsed.pathname + parsed.search,
      method,
      headers: { ...headers },
    };

    const req = https.request(options, (res) => {
      let data = "";
      res.on("data", (chunk: Buffer) => {
        data += chunk.toString();
      });
      res.on("end", () => {
        resolve({
          status: res.statusCode ?? 0,
          headers: res.headers as Record<string, string | string[]>,
          body: data,
        });
      });
    });

    req.on("error", reject);

    if (body) {
      req.write(body);
    }
    req.end();
  });
}

/** DELETE a specific cloud player by its ID. Never throws. */
async function stopPlayerById(cloudPlayerId: string): Promise<void> {
  const url = `${getBaseUrl()}/${cloudPlayerId}`;
  try {
    const auth = makeAuthHeader();
    const res = await httpsRequest("DELETE", url, {
      Authorization: auth,
      "X-Request-ID": crypto.randomUUID(),
    });
    if (res.status === 404) {
      console.log(`AgoraPublisher: player ${cloudPlayerId} already gone`);
    } else if (res.status < 200 || res.status >= 300) {
      console.warn(`AgoraPublisher: delete player ${cloudPlayerId} returned status=${res.status}`);
    }
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`AgoraPublisher: stopPlayerById error for ${cloudPlayerId}: ${msg}`);
  }
}

/**
 * Calls Media Pull Create. Returns the session, or null if Agora rejected.
 * Does NOT throw — all errors are caught and logged.
 */
export async function startPublisher(
  callId: string,
  channel: string,
  videoUrl: string
): Promise<PublisherSession | null> {
  // Duplicate guard
  if (activeSessions.has(callId)) {
    console.warn(`AgoraPublisher: session already active for callId=${callId}`);
    return activeSessions.get(callId)!;
  }

  const baseUrl = getBaseUrl();
  const publisherToken = generatePublisherToken(channel);

  const bodyObj = {
    player: {
      streamUrl: videoUrl,
      channelName: channel,
      uid: PUBLISHER_UID,
      token: publisherToken,
      videoOptions: {
        width: 720,
        height: 1280,
        frameRate: 15,
        bitrate: 800,
        codec: "H264",
      },
    },
  };

  async function doCreate(): Promise<PublisherSession | null> {
    let auth: string;
    try {
      auth = makeAuthHeader();
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      console.error(`AgoraPublisher: cannot build auth header — ${msg}`);
      return null;
    }

    const bodyStr = JSON.stringify(bodyObj);
    let res: { status: number; headers: Record<string, string | string[]>; body: string };
    try {
      res = await httpsRequest("POST", baseUrl, {
        "Content-Type": "application/json",
        Authorization: auth,
        "X-Request-ID": crypto.randomUUID(),
      }, bodyStr);
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      console.error(`AgoraPublisher: request error for callId=${callId}: ${msg}`);
      return null;
    }

    if (res.status === 200 || res.status === 201) {
      let parsed: { player?: { id?: string } };
      try {
        parsed = JSON.parse(res.body) as { player?: { id?: string } };
      } catch {
        console.error(`AgoraPublisher: could not parse response body for callId=${callId}`);
        return null;
      }
      const cloudPlayerId = parsed?.player?.id;
      if (!cloudPlayerId) {
        console.error(`AgoraPublisher: response missing player.id for callId=${callId}`);
        return null;
      }
      const session: PublisherSession = {
        callId,
        cloudPlayerId,
        startedAt: new Date(),
      };
      // Guard: if stopPublisher was called before we got here, don't store and clean up immediately
      if (!activeSessions.has(callId)) {
        activeSessions.set(callId, session);
        console.log(`AgoraPublisher: started cloudPlayerId=${cloudPlayerId} for callId=${callId}`);
      } else {
        // The session for this callId was replaced — this branch shouldn't happen but be safe
        console.warn(`AgoraPublisher: callId=${callId} was already removed before create response arrived; deleting player`);
        void stopPlayerById(cloudPlayerId);
        return null;
      }
      return session;
    }

    if (res.status === 409) {
      // A player with this channel/uid already exists from a previous crash
      const rawResourceId = res.headers["x-resource-id"];
      const conflictingId = Array.isArray(rawResourceId) ? rawResourceId[0] : rawResourceId;
      if (conflictingId) {
        console.warn(`AgoraPublisher: 409 conflict for callId=${callId}; deleting conflicting player ${conflictingId}`);
        await stopPlayerById(conflictingId);
      } else {
        console.warn(`AgoraPublisher: 409 conflict for callId=${callId} but no X-Resource-ID header`);
      }
      return null; // Caller will retry once
    }

    console.warn(`AgoraPublisher: create failed status=${res.status} callId=${callId} body=${res.body}`);
    return null;
  }

  try {
    // First attempt
    let session = await doCreate();
    if (session !== null) return session;

    // If the first attempt got a 409, we deleted the conflict and now retry once.
    // We re-run doCreate — if it 409s again or fails, we return null.
    session = await doCreate();
    return session;
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`AgoraPublisher: unexpected error for callId=${callId}: ${msg}`);
    return null;
  }
}

/**
 * Calls Media Pull Delete for the callId's cloud player, then removes from map.
 * Idempotent — safe to call if no session exists.
 * Does NOT throw.
 */
export async function stopPublisher(callId: string): Promise<void> {
  const session = activeSessions.get(callId);
  if (!session) {
    console.log(`AgoraPublisher: no session for callId=${callId} (already stopped or never started)`);
    return;
  }
  await stopPlayerById(session.cloudPlayerId);
  activeSessions.delete(callId);
  console.log(`AgoraPublisher: stopped callId=${callId}`);
}

/**
 * Stops all active sessions. Called from server startup cleanup.
 * Does NOT throw.
 */
export async function stopAllPublishers(): Promise<void> {
  try {
    const count = activeSessions.size;
    if (count === 0) return;
    console.log(`AgoraPublisher: stopping ${count} dangling sessions on startup`);
    const keys = Array.from(activeSessions.keys());
    await Promise.all(keys.map((callId) => stopPublisher(callId)));
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`AgoraPublisher: stopAllPublishers error: ${msg}`);
  }
}
