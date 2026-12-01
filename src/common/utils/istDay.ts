const IST_OFFSET_MS = 330 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

export function istDateString(d: Date = new Date()): string {
  return new Date(d.getTime() + IST_OFFSET_MS).toISOString().slice(0, 10);
}

export function istDayRange(date: string): { start: Date; end: Date } {
  const start = new Date(`${date}T00:00:00.000+05:30`);
  return { start, end: new Date(start.getTime() + DAY_MS - 1) };
}

// Start of the next IST day after `d`. Money earned today can only be withdrawn from this point on.
export function nextIstDayStart(d: Date = new Date()): Date {
  const today = istDateString(d);
  return new Date(istDayRange(today).start.getTime() + DAY_MS);
}
