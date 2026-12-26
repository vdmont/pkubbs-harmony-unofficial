export interface CacheEntry<T> {
  value: T;
  savedAt: number;
}

/**
 * Simple ArkTS-strict bounded LRU cache using Map insertion order.
 */
export class LruCache<T> {
  private readonly maxEntries: number;
  private readonly map: Map<string, CacheEntry<T>> = new Map<string, CacheEntry<T>>();

  constructor(maxEntries: number) {
    this.maxEntries = maxEntries > 0 ? maxEntries : 1;
  }

  get(key: string): CacheEntry<T> | null {
    const entry: CacheEntry<T> | undefined = this.map.get(key);
    if (entry === undefined) {
      return null;
    }
    this.map.delete(key);
    this.map.set(key, entry);
    return entry;
  }

  set(key: string, value: T, savedAt: number): void {
    if (this.map.has(key)) {
      this.map.delete(key);
    }
    while (this.map.size >= this.maxEntries) {
      const oldestKey: string | undefined = this.map.keys().next().value;
      if (oldestKey === undefined) {
        break;
      }
      this.map.delete(oldestKey);
    }
    this.map.set(key, { value: value, savedAt: savedAt });
  }

  clear(): void {
    this.map.clear();
  }

  size(): number {
    return this.map.size;
  }
}
