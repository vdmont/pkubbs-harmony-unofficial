import {
  AppError,
  AppErrorCode,
  BbsRepository,
  BoardDirectoryData,
  BoardInfo,
  BoardThreadListPage,
  HomeFeedData,
  PostFloor,
  SafeLogger,
  SessionStatus,
  ThreadDetailPage,
  ThreadSummary,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import {
  BbsHtmlResponse,
  BbsHttpClient,
  HostAllowlist,
  PKU_BBS_HOME_URL,
  PKU_BBS_ORIGIN,
  SessionCookieManager
} from '@pkubbs/common_network';
import { CachedPayloadRecord, ReadCacheStore } from '@pkubbs/common_storage';
import { CacheEntry, LruCache } from '../cache/LruCache';
import { BoardDirectoryParser } from '../parser/BoardDirectoryParser';
import { BoardThreadListParser } from '../parser/BoardThreadListParser';
import { HomeFeedParser } from '../parser/HomeFeedParser';
import { ThreadDetailParser } from '../parser/ThreadDetailParser';

export type CacheHitSource = 'l1' | 'l2';

export interface CachedDataResult<T> {
  data: T;
  savedAt: number;
  isFresh: boolean;
  source: CacheHitSource;
}

const TTL_HOME_MS: number = 2 * 60 * 1000;
const TTL_BOARDS_MS: number = 15 * 60 * 1000;
const TTL_BOARD_THREADS_MS: number = 60 * 1000;
const TTL_THREAD_DETAIL_MS: number = 3 * 60 * 1000;

export class PkuBbsRepository implements BbsRepository {
  private readonly httpClient: BbsHttpClient;
  private readonly cookieManager: SessionCookieManager;
  private readonly diskCache: ReadCacheStore | null;

  private readonly homeCache: LruCache<HomeFeedData> = new LruCache<HomeFeedData>(2);
  private readonly boardsCache: LruCache<BoardDirectoryData> = new LruCache<BoardDirectoryData>(15);
  private readonly boardThreadsCache: LruCache<BoardThreadListPage> = new LruCache<BoardThreadListPage>(30);
  private readonly threadDetailCache: LruCache<ThreadDetailPage> = new LruCache<ThreadDetailPage>(40);

  private inFlightHome: Promise<HomeFeedData> | null = null;
  private readonly inFlightBoards: Map<string, Promise<BoardDirectoryData>> =
    new Map<string, Promise<BoardDirectoryData>>();
  private readonly inFlightBoardThreads: Map<string, Promise<BoardThreadListPage>> =
    new Map<string, Promise<BoardThreadListPage>>();
  private readonly inFlightThreads: Map<string, Promise<ThreadDetailPage>> =
    new Map<string, Promise<ThreadDetailPage>>();

  constructor(
    httpClient: BbsHttpClient,
    cookieManager: SessionCookieManager,
    diskCache: ReadCacheStore | null = null
  ) {
    this.httpClient = httpClient;
    this.cookieManager = cookieManager;
    this.diskCache = diskCache;
  }

  private homeKey(): string {
    return 'home:v1';
  }

  private boardsKey(sectionParam: string): string {
    return `boards:${sectionParam.trim() || 'all'}`;
  }

  private boardThreadsKey(boardSlug: string, page: number): string {
    return `board:${boardSlug.trim().toLowerCase()}:p${page}`;
  }

  private threadKey(detailPath: string, page: number): string {
    return `thread:v2:${detailPath.trim().split('#')[0]}:p${page}`;
  }

  private saveToDiskAsync(key: string, kind: string, data: Object, savedAt: number): void {
    if (this.diskCache === null) {
      return;
    }
    try {
      const json: string = JSON.stringify(data);
      this.diskCache.put(key, kind, json, savedAt);
    } catch (_err) {
      // Ignore non-critical disk cache serialization errors
    }
  }

  private async readFromDisk<T>(key: string, ttlMs: number): Promise<CachedDataResult<T> | null> {
    if (this.diskCache === null) {
      return null;
    }
    const rec: CachedPayloadRecord | null = await this.diskCache.get(key);
    if (rec === null) {
      return null;
    }
    try {
      const parsed: T = JSON.parse(rec.payloadJson) as T;
      return {
        data: parsed,
        savedAt: rec.savedAt,
        isFresh: (Date.now() - rec.savedAt) < ttlMs,
        source: 'l2'
      };
    } catch (_err) {
      return null;
    }
  }

  async verifySession(): Promise<SessionStatus> {
    await this.httpClient.verifyAuthenticatedHome();
    return this.cookieManager.getStatus();
  }

  async getCachedHomeFeed(): Promise<CachedDataResult<HomeFeedData> | null> {
    const key: string = this.homeKey();
    const l1: CacheEntry<HomeFeedData> | null = this.homeCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_HOME_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<HomeFeedData> | null = await this.readFromDisk<HomeFeedData>(key, TTL_HOME_MS);
    if (l2 !== null) {
      this.homeCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getHomeFeed(forceRefresh: boolean = false): Promise<HomeFeedData> {
    const key: string = this.homeKey();
    if (!forceRefresh) {
      // Consume startup verifyAuthenticatedHome() HTML to avoid duplicate cold-start GET /home
      const prefetched: string = this.httpClient.consumePrefetchedHomeHtml();
      if (prefetched.length > 0) {
        const seeded: HomeFeedData = HomeFeedParser.parse(prefetched);
        const now: number = Date.now();
        this.homeCache.set(key, seeded, now);
        this.saveToDiskAsync(key, 'home', seeded, now);
        SafeLogger.info(
          `[DATA] Home seeded from startup verify: topTen=${seeded.topTen.length} hotBoards=${seeded.hotBoards.length}`
        );
        return seeded;
      }
    }
    if (this.inFlightHome !== null) {
      return this.inFlightHome;
    }
    const task: Promise<HomeFeedData> = this.fetchHomeNetwork(key);
    this.inFlightHome = task;
    try {
      return await task;
    } finally {
      this.inFlightHome = null;
    }
  }

  private async fetchHomeNetwork(key: string): Promise<HomeFeedData> {
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(PKU_BBS_HOME_URL);
    const data: HomeFeedData = HomeFeedParser.parse(resp.html);
    const now: number = Date.now();
    this.homeCache.set(key, data, now);
    this.saveToDiskAsync(key, 'home', data, now);
    SafeLogger.info(`[DATA] Home parsed: topTen=${data.topTen.length} hotBoards=${data.hotBoards.length}`);
    return data;
  }

  async getTopTen(): Promise<ThreadSummary[]> {
    const feed: HomeFeedData = await this.getHomeFeed(false);
    return feed.topTen;
  }

  async getCachedBoardDirectory(sectionParam: string = ''): Promise<CachedDataResult<BoardDirectoryData> | null> {
    const key: string = this.boardsKey(sectionParam);
    const l1: CacheEntry<BoardDirectoryData> | null = this.boardsCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_BOARDS_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<BoardDirectoryData> | null =
      await this.readFromDisk<BoardDirectoryData>(key, TTL_BOARDS_MS);
    if (l2 !== null) {
      this.boardsCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getBoardDirectory(sectionParam: string = '', forceRefresh: boolean = false): Promise<BoardDirectoryData> {
    const trimmed: string = sectionParam.trim();
    const key: string = this.boardsKey(trimmed);
    if (!forceRefresh) {
      const cached: CachedDataResult<BoardDirectoryData> | null = await this.getCachedBoardDirectory(trimmed);
      if (cached !== null && cached.isFresh) {
        SafeLogger.info(`[CACHE] Hit ${cached.source} boards section=${trimmed || 'all'} fresh=true`);
        return cached.data;
      }
    }
    const pending: Promise<BoardDirectoryData> | undefined = this.inFlightBoards.get(key);
    if (pending !== undefined) {
      return pending;
    }
    const task: Promise<BoardDirectoryData> = this.fetchBoardsNetwork(trimmed, key);
    this.inFlightBoards.set(key, task);
    try {
      return await task;
    } finally {
      this.inFlightBoards.delete(key);
    }
  }

  private async fetchBoardsNetwork(trimmed: string, key: string): Promise<BoardDirectoryData> {
    const url: string = trimmed.length > 0
      ? `${PKU_BBS_ORIGIN}/boards?section=${encodeURIComponent(trimmed)}`
      : `${PKU_BBS_ORIGIN}/boards`;
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(url);
    const data: BoardDirectoryData = BoardDirectoryParser.parse(resp.html, trimmed);
    const now: number = Date.now();
    this.boardsCache.set(key, data, now);
    this.saveToDiskAsync(key, 'boards', data, now);
    SafeLogger.info(
      `[DATA] Boards parsed: section=${trimmed || 'all'} zones=${data.zones.length} boards=${data.boards.length}`
    );
    return data;
  }

  async getBoards(): Promise<BoardInfo[]> {
    const directory: BoardDirectoryData = await this.getBoardDirectory('', false);
    return directory.boards;
  }

  async getCachedBoardThreadListPage(
    boardSlug: string,
    page: number = 1
  ): Promise<CachedDataResult<BoardThreadListPage> | null> {
    const safePage: number = page > 0 ? Math.floor(page) : 1;
    const key: string = this.boardThreadsKey(boardSlug, safePage);
    const l1: CacheEntry<BoardThreadListPage> | null = this.boardThreadsCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_BOARD_THREADS_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<BoardThreadListPage> | null =
      await this.readFromDisk<BoardThreadListPage>(key, TTL_BOARD_THREADS_MS);
    if (l2 !== null) {
      this.boardThreadsCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getBoardThreadListPage(
    boardSlug: string,
    page: number = 1,
    forceRefresh: boolean = false
  ): Promise<BoardThreadListPage> {
    const safeSlug: string = boardSlug.trim();
    if (safeSlug.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Board slug cannot be empty');
    }
    const safePage: number = page > 0 ? Math.floor(page) : 1;
    const key: string = this.boardThreadsKey(safeSlug, safePage);
    if (!forceRefresh) {
      const cached: CachedDataResult<BoardThreadListPage> | null =
        await this.getCachedBoardThreadListPage(safeSlug, safePage);
      if (cached !== null && cached.isFresh) {
        SafeLogger.info(`[CACHE] Hit ${cached.source} board=${safeSlug} p=${safePage} fresh=true`);
        return cached.data;
      }
    }
    const pending: Promise<BoardThreadListPage> | undefined = this.inFlightBoardThreads.get(key);
    if (pending !== undefined) {
      return pending;
    }
    const task: Promise<BoardThreadListPage> = this.fetchBoardThreadsNetwork(safeSlug, safePage, key);
    this.inFlightBoardThreads.set(key, task);
    try {
      return await task;
    } finally {
      this.inFlightBoardThreads.delete(key);
    }
  }

  private async fetchBoardThreadsNetwork(
    safeSlug: string,
    safePage: number,
    key: string
  ): Promise<BoardThreadListPage> {
    const baseUrl: string = `${PKU_BBS_ORIGIN}/boards/${encodeURIComponent(safeSlug)}`;
    const url: string = safePage > 1 ? `${baseUrl}?page=${safePage}` : baseUrl;
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(url);
    const parsed: BoardThreadListPage = BoardThreadListParser.parse(resp.html, safeSlug, safePage);
    const now: number = Date.now();
    this.boardThreadsCache.set(key, parsed, now);
    this.saveToDiskAsync(key, 'board_threads', parsed, now);
    SafeLogger.info(
      `[DATA] BoardThreads parsed: slug=${safeSlug} page=${parsed.currentPage}/${parsed.totalPages} rows=${parsed.threads.length}`
    );
    return parsed;
  }

  async getBoardThreads(boardId: string, page: number): Promise<ThreadSummary[]> {
    const res: BoardThreadListPage = await this.getBoardThreadListPage(boardId, page, false);
    return res.threads;
  }

  async getCachedThreadDetailPage(
    detailPath: string,
    page: number = 1
  ): Promise<CachedDataResult<ThreadDetailPage> | null> {
    const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, detailPath);
    if (resolved === null) {
      return null;
    }
    const relPath: string = resolved.startsWith(PKU_BBS_ORIGIN)
      ? resolved.substring(PKU_BBS_ORIGIN.length)
      : detailPath;
    const safePage: number = page > 0 ? Math.floor(page) : 1;
    const key: string = this.threadKey(relPath, safePage);
    const l1: CacheEntry<ThreadDetailPage> | null = this.threadDetailCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_THREAD_DETAIL_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<ThreadDetailPage> | null =
      await this.readFromDisk<ThreadDetailPage>(key, TTL_THREAD_DETAIL_MS);
    if (l2 !== null) {
      this.threadDetailCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getThreadDetailPage(
    detailPath: string,
    page: number = 1,
    forceRefresh: boolean = false
  ): Promise<ThreadDetailPage> {
    const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, detailPath);
    if (resolved === null) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Invalid BBS thread detail path');
    }
    const relPath: string = resolved.startsWith(PKU_BBS_ORIGIN)
      ? resolved.substring(PKU_BBS_ORIGIN.length)
      : detailPath;
    const safePage: number = page > 0 ? Math.floor(page) : 1;
    const key: string = this.threadKey(relPath, safePage);
    if (!forceRefresh) {
      const cached: CachedDataResult<ThreadDetailPage> | null =
        await this.getCachedThreadDetailPage(relPath, safePage);
      if (cached !== null && cached.isFresh) {
        SafeLogger.info(`[CACHE] Hit ${cached.source} thread=${sanitizeUrlForLog(resolved)} p=${safePage} fresh=true`);
        return cached.data;
      }
    }
    const pending: Promise<ThreadDetailPage> | undefined = this.inFlightThreads.get(key);
    if (pending !== undefined) {
      return pending;
    }
    const task: Promise<ThreadDetailPage> = this.fetchThreadDetailNetwork(resolved, relPath, safePage, key);
    this.inFlightThreads.set(key, task);
    try {
      return await task;
    } finally {
      this.inFlightThreads.delete(key);
    }
  }

  private async fetchThreadDetailNetwork(
    resolved: string,
    relPath: string,
    safePage: number,
    key: string
  ): Promise<ThreadDetailPage> {
    let url: string = resolved;
    const isTopicPath: boolean = resolved.toLowerCase().includes('/topics/');
    if (safePage > 1 && isTopicPath) {
      const baseNoHash: string = resolved.split('#')[0];
      if (/[?&]page=\d+/i.test(baseNoHash)) {
        url = baseNoHash.replace(/([?&])page=\d+/i, `$1page=${safePage}`);
      } else {
        url = `${baseNoHash}${baseNoHash.indexOf('?') >= 0 ? '&' : '?'}page=${safePage}`;
      }
    }
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(url);
    const parsed: ThreadDetailPage = ThreadDetailParser.parse(resp.html, relPath, safePage);
    const now: number = Date.now();
    this.threadDetailCache.set(key, parsed, now);
    this.saveToDiskAsync(key, 'thread', parsed, now);
    SafeLogger.info(
      `[DATA] Thread parsed: path=${sanitizeUrlForLog(url)} page=${parsed.currentPage}/${parsed.totalPages} floors=${parsed.posts.length}`
    );
    return parsed;
  }

  async getThreadPosts(_boardId: string, threadId: string, page: number): Promise<PostFloor[]> {
    const res: ThreadDetailPage = await this.getThreadDetailPage(`/topics/${encodeURIComponent(threadId)}`, page, false);
    return res.posts;
  }

  async clearAllCaches(): Promise<void> {
    this.homeCache.clear();
    this.boardsCache.clear();
    this.boardThreadsCache.clear();
    this.threadDetailCache.clear();
    this.httpClient.clearCaches();
    if (this.diskCache !== null) {
      await this.diskCache.clearAll();
    }
  }
}
