export class HttpError extends Error {
  status: number;
  // Optional: sent as the Retry-After header (seconds), for example with 429 "try again later".
  retryAfterSec?: number;

  constructor(status: number, message: string, retryAfterSec?: number) {
    super(message);
    this.status = status;
    this.retryAfterSec = retryAfterSec;
  }
}
