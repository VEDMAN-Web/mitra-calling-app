// Runs at most `max` jobs at once; the rest wait in line (first come, first served). A finished job hands its slot
// straight to the next waiter so a new arrival cannot jump the queue. When `maxWaiting` jobs are already waiting, a new
// one is refused at once with onFull() instead of waiting minutes (a long wait ends in an app timeout and piles up memory).
export function createLimiter(max: number, maxWaiting: number, onFull: () => Error) {
  let active = 0;
  const waiting: Array<() => void> = [];
  return async function limit<T>(fn: () => Promise<T>): Promise<T> {
    if (active >= max) {
      if (waiting.length >= maxWaiting) throw onFull();
      await new Promise<void>((resolve) => waiting.push(resolve));
    } else {
      active++;
    }
    try {
      return await fn();
    } finally {
      const next = waiting.shift();
      if (next) next();
      else active--;
    }
  };
}
