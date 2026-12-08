import fs from "fs";
import { HttpError } from "./HttpError";

const API_BASE = "https://video.bunnycdn.com/library";
const VIDEO_ID_PATTERN = /\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\//i;

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new HttpError(500, `${name} is not configured`);
  return value;
}

function authHeaders(extra?: Record<string, string>): Record<string, string> {
  return { AccessKey: requireEnv("BUNNY_STREAM_API_KEY"), ...extra };
}

function videosUrl(path = ""): string {
  return `${API_BASE}/${requireEnv("BUNNY_STREAM_LIBRARY_ID")}/videos${path}`;
}

function playbackUrl(videoId: string): string {
  return `https://${requireEnv("BUNNY_STREAM_CDN_HOSTNAME")}/${videoId}/playlist.m3u8`;
}

async function createVideo(title: string): Promise<string> {
  const res = await fetch(videosUrl(), {
    method: "POST",
    headers: authHeaders({ "Content-Type": "application/json" }),
    body: JSON.stringify({ title }),
  });
  if (!res.ok) throw new HttpError(502, `Bunny Stream create video failed (${res.status}): ${await res.text()}`);
  const { guid } = (await res.json()) as { guid: string };
  return guid;
}

export async function uploadPreviewVideo(
  localFilePath: string,
  fileName: string,
  _mimeType: string,
  partnerId: string
): Promise<string> {
  const videoId = await createVideo(`${partnerId}/${fileName}`);

  try {
    const buffer = await fs.promises.readFile(localFilePath);
    const res = await fetch(videosUrl(`/${videoId}`), {
      method: "PUT",
      headers: authHeaders({ "Content-Type": "application/octet-stream" }),
      body: buffer,
    });
    if (!res.ok) throw new HttpError(502, `Bunny Stream upload failed (${res.status}): ${await res.text()}`);
  } catch (err) {
    // Clean up the empty video record on ANY failure, including a thrown network error
    // (e.g. "fetch failed"), not just a non-ok response - otherwise it's orphaned forever.
    await deleteStreamVideo(videoId).catch(() => {});
    throw err;
  }

  return playbackUrl(videoId);
}

export function extractStreamVideoId(url: string): string | null {
  const match = url.match(VIDEO_ID_PATTERN);
  return match ? match[1] : null;
}

export async function deleteStreamVideo(videoId: string): Promise<void> {
  const res = await fetch(videosUrl(`/${videoId}`), {
    method: "DELETE",
    headers: authHeaders(),
  });
  if (!res.ok && res.status !== 404) throw new HttpError(502, `Bunny Stream delete failed (${res.status}): ${await res.text()}`);
}
