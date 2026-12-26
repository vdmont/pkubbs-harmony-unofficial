export class ConcurrencyGate {
  private readonly maxConcurrent: number;
  private activeCount: number = 0;
  private readonly waiters: Array<() => void> = [];

  constructor(maxConcurrent: number = 3) {
    this.maxConcurrent = maxConcurrent > 0 ? maxConcurrent : 1;
  }

  async acquire(): Promise<void> {
    if (this.activeCount < this.maxConcurrent) {
      this.activeCount++;
      return;
    }
    return new Promise<void>((resolve: () => void) => {
      this.waiters.push(resolve);
    });
  }

  release(): void {
    const next: (() => void) | undefined = this.waiters.shift();
    if (next !== undefined) {
      next();
      return;
    }
    if (this.activeCount > 0) {
      this.activeCount--;
    }
  }
}

export class TokenBucket {
  private readonly capacity: number;
  private readonly refillPerMs: number;
  private tokens: number;
  private lastRefillMs: number;

  constructor(capacity: number = 4, refillPerSecond: number = 2) {
    this.capacity = capacity > 0 ? capacity : 1;
    this.refillPerMs = (refillPerSecond > 0 ? refillPerSecond : 1) / 1000;
    this.tokens = this.capacity;
    this.lastRefillMs = Date.now();
  }

  private refill(): void {
    const now: number = Date.now();
    const elapsed: number = now - this.lastRefillMs;
    if (elapsed > 0) {
      this.tokens = Math.min(this.capacity, this.tokens + elapsed * this.refillPerMs);
      this.lastRefillMs = now;
    }
  }

  async consume(): Promise<void> {
    this.refill();
    if (this.tokens >= 1) {
      this.tokens -= 1;
      return;
    }
    const deficit: number = 1 - this.tokens;
    const waitMs: number = Math.ceil(deficit / this.refillPerMs);
    await new Promise<void>((resolve: () => void) => {
      setTimeout(() => {
        resolve();
      }, waitMs);
    });
    this.refill();
    this.tokens = Math.max(0, this.tokens - 1);
  }
}

export class RetryPolicy {
  private static readonly MAX_GET_RETRIES: number = 2;

  /**
   * Non-GET requests (POST/PUT/DELETE) NEVER auto-retry to avoid duplicate posts.
   */
  static shouldRetry(method: string, statusCode: number, attempt: number): boolean {
    if (method.toUpperCase() !== 'GET') {
      return false;
    }
    if (attempt >= RetryPolicy.MAX_GET_RETRIES) {
      return false;
    }
    return statusCode === 429 || statusCode === 502 || statusCode === 503 || statusCode === 504;
  }

  static computeBackoffMs(attempt: number, retryAfterHeader?: string): number {
    if (retryAfterHeader !== undefined) {
      const seconds: number = Number.parseInt(retryAfterHeader.trim(), 10);
      if (!Number.isNaN(seconds) && seconds > 0) {
        return Math.min(seconds * 1000, 30000);
      }
    }
    return attempt === 0 ? 1000 : 3000;
  }
}
