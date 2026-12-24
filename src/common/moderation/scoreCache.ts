import crypto from "crypto";
import fs from "fs";

// Remembers the score of files already checked, by the SHA-256 of their content, so the same file sent again (a retry of
// a rejected photo, the same video added twice) is answered at once. The score alone is stored, never the file.
// In memory only: gone on restart, not shared between server instances, and small on purpose.
const MAX_ENTRIES = 300;
const TTL_MS = 60 * 60 * 1000;

const entries = new Map<string, { score: number; at: number }>();

export function hashFile(filePath: string): Promise<string> {
  return new Promise((resolve, reject) => {
    const hash = crypto.createHash("sha256");
    fs.createReadStream(filePath)
      .on("data", (chunk) => hash.update(chunk))
      .on("error", reject)
      .on("end", () => resolve(hash.digest("hex")));
  });
}

export function cachedScore(key: string): number | undefined {
  const hit = entries.get(key);
  if (!hit) return undefined;
  if (Date.now() - hit.at > TTL_MS) {
    entries.delete(key);
    return undefined;
  }
  return hit.score;
}

export function rememberScore(key: string, score: number): void {
  entries.delete(key);
  entries.set(key, { score, at: Date.now() });
  if (entries.size > MAX_ENTRIES) entries.delete(entries.keys().next().value as string); // oldest first
}

export function clearScoreCache(): void {
  entries.clear();
}
