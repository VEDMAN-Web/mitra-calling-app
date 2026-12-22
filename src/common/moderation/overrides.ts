// Values the admin set from the admin panel (stored in the ModerationSettings collection). They are loaded into this
// small in-memory holder so moderationConfig() can stay synchronous. A missing key means "use .env / the built-in default".
export interface ModerationOverrides {
  enabled?: boolean;
  threshold?: number;
  videoThreshold?: number;
  scanAdmin?: boolean;
}

let current: ModerationOverrides = {};

export function setModerationOverrides(next: ModerationOverrides): void {
  current = { ...next };
}

export function getModerationOverrides(): ModerationOverrides {
  return current;
}
