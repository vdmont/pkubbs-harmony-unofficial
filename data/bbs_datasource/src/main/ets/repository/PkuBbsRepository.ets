import {
  AppError,
  AppErrorCode,
  BbsRepository,
  BoardDirectoryData,
  BoardInfo,
  BoardThreadListPage,
  CorpusDirectory,
  CreateReplyRequest,
  CreateTopicRequest,
  EditPostRequest,
  EditPostSeed,
  HomeFeedData,
  NotificationsPage,
  PostFloor,
  PostReactionResult,
  PublishPostResult,
  ReportCategory,
  SafeLogger,
  ServerFavoriteBoard,
  SessionStatus,
  ThreadDetailPage,
  ThreadSummary,
  UploadedMediaAttachment,
  UserProfileSummary,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import {
  BbsHtmlResponse,
  BbsHttpClient,
  BbsJsonPostResponse,
  HostAllowlist,
  PKU_BBS_HOME_URL,
  PKU_BBS_ORIGIN,
  SessionCookieManager
} from '@pkubbs/common_network';
import { CachedPayloadRecord, ReadCacheStore } from '@pkubbs/common_storage';
import { CacheEntry, LruCache } from '../cache/LruCache';
import { BoardDirectoryParser, mergeBoardListsNonClobbering } from '../parser/BoardDirectoryParser';
import { BoardThreadListParser } from '../parser/BoardThreadListParser';
import {
  BODY_MAX_CHARS,
  ComposeFormatUtil,
  TITLE_MAX_WIDTH
} from '../parser/ComposeFormatUtil';
import {
  HTML_MAX_BYTES,
  MarkdownToBbsHtml,
  MAX_UPLOAD_BYTES
} from '../parser/MarkdownToBbsHtml';
import { HomeFeedParser } from '../parser/HomeFeedParser';
import { NotificationsParser } from '../parser/NotificationsParser';
import { ServerFavoritesParser } from '../parser/ServerFavoritesParser';
import { ThreadDetailParser } from '../parser/ThreadDetailParser';
import { UserProfileParser } from '../parser/UserProfileParser';

export type CacheHitSource = 'l1' | 'l2';

export interface CachedDataResult<T> {
  data: T;
  savedAt: number;
  isFresh: boolean;
  source: CacheHitSource;
}

const TTL_HOME_MS: number = 2 * 60 * 1000;
const TTL_BOARDS_MS: number = 15 * 60 * 1000;
const TTL_BOARD_INDEX_MS: number = 24 * 60 * 60 * 1000;
const TTL_BOARD_THREADS_MS: number = 60 * 1000;
const TTL_THREAD_DETAIL_MS: number = 3 * 60 * 1000;
const TTL_PROFILE_MS: number = 5 * 60 * 1000;
const TTL_SERVER_FAVS_MS: number = 5 * 60 * 1000;
const TTL_NOTIFICATIONS_MS: number = 60 * 1000;
const MAX_INDEX_ZONES: number = 20;

export class PkuBbsRepository implements BbsRepository {
  private readonly httpClient: BbsHttpClient;
  private readonly cookieManager: SessionCookieManager;
  private readonly diskCache: ReadCacheStore | null;

  private readonly homeCache: LruCache<HomeFeedData> = new LruCache<HomeFeedData>(2);
  private readonly boardsCache: LruCache<BoardDirectoryData> = new LruCache<BoardDirectoryData>(25);
  private readonly boardThreadsCache: LruCache<BoardThreadListPage> = new LruCache<BoardThreadListPage>(30);
  private readonly threadDetailCache: LruCache<ThreadDetailPage> = new LruCache<ThreadDetailPage>(40);
  private readonly profileCache: LruCache<UserProfileSummary> = new LruCache<UserProfileSummary>(2);
  private readonly serverFavsCache: LruCache<ServerFavoriteBoard[]> = new LruCache<ServerFavoriteBoard[]>(2);
  private readonly notificationsCache: LruCache<NotificationsPage> = new LruCache<NotificationsPage>(10);
  private allBoardsIndexMap: Map<string, BoardInfo> = new Map<string, BoardInfo>();
  private boardIndexSavedAt: number = 0;

  private inFlightHome: Promise<HomeFeedData> | null = null;
  private inFlightBoardIndex: Promise<BoardInfo[]> | null = null;
  private inFlightProfile: Promise<UserProfileSummary | null> | null = null;
  private inFlightServerFavs: Promise<ServerFavoriteBoard[]> | null = null;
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
    return `boards:v2:${sectionParam.trim() || 'all'}`;
  }

  private boardThreadsKey(boardSlug: string, page: number): string {
    return `board:${boardSlug.trim().toLowerCase()}:p${page}`;
  }

  private threadKey(detailPath: string, page: number): string {
    return `thread:v4:${detailPath.trim().split('#')[0]}:p${page}`;
  }

  private boardIndexKey(): string {
    return 'boards:index:v1';
  }

  private profileKey(): string {
    return 'profile:v1';
  }

  private serverFavsKey(): string {
    return 'server_favorites:v1';
  }

  private notificationsKey(filter: string, page: number): string {
    return `notifications:${filter.trim() || 'all'}:p${page}`;
  }

  private mergeIntoAllBoardsIndex(boards: BoardInfo[]): void {
    if (boards.length === 0) {
      return;
    }
    const current: BoardInfo[] = [];
    this.allBoardsIndexMap.forEach((b: BoardInfo) => {
      current.push(b);
    });
    const merged: BoardInfo[] = mergeBoardListsNonClobbering(current, boards);
    this.allBoardsIndexMap.clear();
    for (let i = 0; i < merged.length; i++) {
      this.allBoardsIndexMap.set(merged[i].slug.toLowerCase(), merged[i]);
    }
  }

  private currentIndexedBoards(): BoardInfo[] {
    const out: BoardInfo[] = [];
    this.allBoardsIndexMap.forEach((b: BoardInfo) => {
      out.push(b);
    });
    return out;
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
        this.mergeIntoAllBoardsIndex(seeded.hotBoards);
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

  private syncCsrfFromHtml(html: string): void {
    const token: string = ComposeFormatUtil.extractCsrfTokenFromHtml(html);
    if (token.length > 0) {
      this.httpClient.setCsrfToken(token);
    }
  }

  private async ensureCsrfToken(): Promise<void> {
    if (this.httpClient.hasCsrfToken()) {
      return;
    }
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(PKU_BBS_HOME_URL);
    this.syncCsrfFromHtml(resp.html);
  }

  private extractLocationFromResponse(bodyText: string): string {
    try {
      if (bodyText.trim().startsWith('{')) {
        const parsed: Record<string, Object | undefined> = JSON.parse(bodyText) as Record<string, Object | undefined>;
        const loc: Object | undefined = parsed['location'];
        if (typeof loc === 'string' && loc.trim().length > 0) {
          return loc.trim();
        }
      }
    } catch (_err) {
      // Ignore non-JSON body
    }
    return '';
  }

  async toggleServerFavoriteBoard(boardSlug: string, add: boolean): Promise<void> {
    const slug: string = boardSlug.trim();
    if (slug.length === 0) {
      return;
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/boards/${encodeURIComponent(slug)}/favorite`;
    const body: string = JSON.stringify({ action: add ? 'add' : 'remove' });
    await this.httpClient.postJson(url, body);
    this.serverFavsCache.clear();
  }

  /**
   * Publishes a new topic using exact verified PostForm (`CfgcJJPS.js`) schema.
   * ZERO automatic retries on POST.
   */
  async createTopic(req: CreateTopicRequest): Promise<PublishPostResult> {
    const safeSlug: string = req.boardSlug.trim();
    const safeTitle: string = req.title.trim();
    const safeBody: string = req.plainBody;
    if (safeSlug.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Board slug cannot be empty');
    }
    if (safeTitle.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Title cannot be empty');
    }
    if (ComposeFormatUtil.computeTitleWidth(safeTitle) > TITLE_MAX_WIDTH) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Title exceeds 48 weighted units');
    }
    if (safeBody.trim().length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body cannot be empty');
    }
    if (safeBody.length > BODY_MAX_CHARS) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body exceeds maximum length');
    }
    await this.ensureCsrfToken();
    const html: string = MarkdownToBbsHtml.toHtml(safeBody);
    if (html.length > HTML_MAX_BYTES) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Formatted body exceeds maximum HTML size');
    }
    const url: string = `${PKU_BBS_ORIGIN}/api/boards/${encodeURIComponent(safeSlug)}/topics`;
    const payload: Record<string, Object> = {
      'title': safeTitle,
      'html': html,
      'mediaIds': req.mediaIds ?? [],
      'keepAttachmentIds': [],
      'signature': 'none',
      'notifyReplies': req.notifyReplies && !req.anonymous,
      'anonymous': req.anonymous,
      'noReply': req.noReply,
      'submissionKey': req.submissionKey.length > 0 ? req.submissionKey : ComposeFormatUtil.generateSubmissionKey()
    };
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, JSON.stringify(payload));
    this.boardThreadsCache.clear();
    return { location: this.extractLocationFromResponse(resp.bodyText) };
  }

  /**
   * Publishes a reply to a topic/floor using exact verified PostForm (`CfgcJJPS.js`) schema.
   * ZERO automatic retries on POST.
   */
  async createReply(req: CreateReplyRequest): Promise<PublishPostResult> {
    const safeTopicId: string = req.topicId.trim();
    const safeTitle: string = req.title.trim().length > 0 ? req.title.trim() : 'Re: ';
    const safeBody: string = req.plainBody;
    if (!/^\d+$/.test(safeTopicId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid topic ID');
    }
    if (ComposeFormatUtil.computeTitleWidth(safeTitle) > TITLE_MAX_WIDTH) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Title exceeds 48 weighted units');
    }
    if (safeBody.trim().length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body cannot be empty');
    }
    if (safeBody.length > BODY_MAX_CHARS) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body exceeds maximum length');
    }
    await this.ensureCsrfToken();
    const html: string = MarkdownToBbsHtml.toHtml(safeBody);
    if (html.length > HTML_MAX_BYTES) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Formatted body exceeds maximum HTML size');
    }
    const url: string = `${PKU_BBS_ORIGIN}/api/topics/${encodeURIComponent(safeTopicId)}/replies`;
    const payload: Record<string, Object> = {
      'title': safeTitle,
      'html': html,
      'mediaIds': req.mediaIds ?? [],
      'keepAttachmentIds': [],
      'signature': 'none',
      'notifyReplies': req.notifyReplies && !req.anonymous,
      'anonymous': req.anonymous,
      'submissionKey': req.submissionKey.length > 0 ? req.submissionKey : ComposeFormatUtil.generateSubmissionKey()
    };
    const parentNum: number = /^\d+$/.test(req.parentPostId.trim()) ? parseInt(req.parentPostId.trim(), 10) : 0;
    if (req.quoteEnabled && parentNum > 0) {
      payload['parentPostId'] = parentNum;
    }
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, JSON.stringify(payload));
    this.threadDetailCache.clear();
    return { location: this.extractLocationFromResponse(resp.bodyText) };
  }

  /**
   * Uploads an image/attachment via verified `POST /api/attachments` multipart FormData.
   * ZERO automatic retries on POST.
   */
  async uploadAttachment(
    targetJson: string,
    filename: string,
    contentType: string,
    bytes: ArrayBuffer
  ): Promise<UploadedMediaAttachment> {
    if (bytes.byteLength <= 0 || bytes.byteLength > MAX_UPLOAD_BYTES) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Attachment size exceeds 20 MB limit');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/attachments`;
    const uploadKey: string = ComposeFormatUtil.generateSubmissionKey();
    const resp: BbsJsonPostResponse = await this.httpClient.postMultipart(
      url,
      targetJson,
      uploadKey,
      filename,
      contentType,
      bytes
    );
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(resp.bodyText) as Record<string, Object | undefined>;
      const idRaw: Object | undefined = parsed['id'];
      const idNum: number = typeof idRaw === 'number'
        ? idRaw
        : (typeof idRaw === 'string' && /^\d+$/.test(idRaw) ? parseInt(idRaw, 10) : 0);
      if (idNum <= 0) {
        throw new AppError(AppErrorCode.PARSE_ERROR, 'Missing attachment ID in upload response');
      }
      return {
        id: idNum,
        uploadId: typeof parsed['uploadId'] === 'string' ? (parsed['uploadId'] as string) : uploadKey,
        url: typeof parsed['url'] === 'string' ? (parsed['url'] as string) : '',
        filename: typeof parsed['filename'] === 'string' ? (parsed['filename'] as string) : filename,
        isImage: parsed['isImage'] === true,
        temporary: parsed['temporary'] !== false,
        sizeBytes: bytes.byteLength
      };
    } catch (err) {
      if (err instanceof AppError) {
        throw err;
      }
      throw new AppError(AppErrorCode.PARSE_ERROR, 'Failed to parse attachment upload response');
    }
  }

  /**
   * Deletes an unpublished temporary attachment via verified `DELETE /api/attachments/uploads/<id>`.
   * ZERO automatic retries.
   */
  async deleteTemporaryAttachment(attachmentId: number): Promise<void> {
    if (attachmentId <= 0 || !Number.isInteger(attachmentId)) {
      return;
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/attachments/uploads/${attachmentId}`;
    await this.httpClient.deleteRequest(url);
  }

  /**
   * Opens a notification via verified `POST /api/notifications/<id>/open` to mark it read
   * and retrieve its canonical target route (e.g., `/topics/<id>?post=<id>`).
   * ZERO automatic retries on POST.
   */
  async openNotification(notificationId: string): Promise<string> {
    const safeId: string = notificationId.trim();
    if (!/^\d+$/.test(safeId)) {
      return '';
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/notifications/${encodeURIComponent(safeId)}/open`;
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, '{}');
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(resp.bodyText) as Record<string, Object | undefined>;
      const target: Object | undefined = parsed['target'];
      if (typeof target === 'string') {
        return target.trim();
      }
    } catch (_err) {
      // Ignore parse warning
    }
    return '';
  }

  /**
   * Fetches an editable post seed via verified `GET /api/content/posts/<postId>` for Edit mode.
   * Returns raw TipTap source HTML (no server-side hljs spans or pre-rendered KaTeX markup).
   */
  async getPostForEdit(postId: string): Promise<EditPostSeed> {
    const safePostId: string = postId.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/content/posts/${encodeURIComponent(safePostId)}`;
    const bodyText: string = await this.httpClient.getJson(url);
    try {
      const root: Record<string, Object | undefined> = JSON.parse(bodyText) as Record<string, Object | undefined>;
      const postObj: Record<string, Object | undefined> = (root['post'] !== undefined && typeof root['post'] === 'object')
        ? (root['post'] as Record<string, Object | undefined>)
        : root;
      const title: string = typeof postObj['title'] === 'string' ? (postObj['title'] as string) : '';
      const html: string = typeof postObj['html'] === 'string' ? (postObj['html'] as string) : '';
      const editStamp: string = typeof postObj['editStamp'] === 'string'
        ? (postObj['editStamp'] as string)
        : (typeof postObj['editStamp'] === 'number' ? `${postObj['editStamp'] as number}` : '');
      const attachments: UploadedMediaAttachment[] = [];
      const rawAtts: Object | undefined = postObj['attachments'];
      if (Array.isArray(rawAtts)) {
        for (let i = 0; i < rawAtts.length; i++) {
          const item: Record<string, Object | undefined> = rawAtts[i] as Record<string, Object | undefined>;
          const idVal: Object | undefined = item['id'];
          const idNum: number = typeof idVal === 'number'
            ? idVal
            : (typeof idVal === 'string' && /^\d+$/.test(idVal) ? parseInt(idVal, 10) : 0);
          if (idNum > 0) {
            attachments.push({
              id: idNum,
              uploadId: `${idNum}`,
              url: typeof item['url'] === 'string' ? (item['url'] as string) : `/media/attachments/${idNum}`,
              filename: typeof item['filename'] === 'string' ? (item['filename'] as string) : `${idNum}`,
              isImage: item['isImage'] !== false,
              temporary: false,
              sizeBytes: typeof item['size'] === 'number' ? (item['size'] as number) : 0
            });
          }
        }
      }
      return {
        postId: safePostId,
        title: title,
        html: html,
        editStamp: editStamp,
        attachments: attachments
      };
    } catch (err) {
      if (err instanceof AppError) {
        throw err;
      }
      throw new AppError(AppErrorCode.PARSE_ERROR, 'Failed to parse post for editing');
    }
  }

  /**
   * Edits an existing post via verified `POST /api/posts/<postId>/revisions`.
   * ZERO automatic retries on POST.
   */
  async editPost(req: EditPostRequest): Promise<PublishPostResult> {
    const safePostId: string = req.postId.trim();
    const safeTitle: string = req.title.trim();
    const safeBody: string = req.plainBody;
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    if (safeTitle.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Title cannot be empty');
    }
    if (ComposeFormatUtil.computeTitleWidth(safeTitle) > TITLE_MAX_WIDTH) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Title exceeds maximum weighted width');
    }
    if (safeBody.trim().length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body cannot be empty');
    }
    if (safeBody.length > BODY_MAX_CHARS) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Body exceeds maximum length');
    }
    await this.ensureCsrfToken();
    const html: string = MarkdownToBbsHtml.toHtml(safeBody);
    if (html.length > HTML_MAX_BYTES) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Formatted body exceeds maximum HTML size');
    }
    const url: string = `${PKU_BBS_ORIGIN}/api/posts/${encodeURIComponent(safePostId)}/revisions`;
    const payload: Record<string, Object> = {
      'title': safeTitle,
      'html': html,
      'mediaIds': req.mediaIds ?? [],
      'keepAttachmentIds': req.keepAttachmentIds ?? [],
      'editStamp': req.editStamp,
      'signature': 'none',
      'submissionKey': req.submissionKey.length > 0 ? req.submissionKey : ComposeFormatUtil.generateSubmissionKey()
    };
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, JSON.stringify(payload));
    this.threadDetailCache.clear();
    return { location: this.extractLocationFromResponse(resp.bodyText) };
  }

  /**
   * Deletes an existing post via verified `POST /api/posts/<postId>/delete`.
   * ZERO automatic retries on POST.
   */
  async deletePost(postId: string): Promise<void> {
    const safePostId: string = postId.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/posts/${encodeURIComponent(safePostId)}/delete`;
    await this.httpClient.postJson(url, JSON.stringify({ note: '' }));
    this.threadDetailCache.clear();
  }

  /**
   * Reacts to a floor (`like`, `dislike`, or `none`) via verified `/api/posts/<id>/reaction`.
   * ZERO automatic retries on POST.
   */
  async reactToPost(postId: string, value: string): Promise<PostReactionResult> {
    const safePostId: string = postId.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    const safeValue: string = (value === 'like' || value === 'dislike') ? value : 'none';
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/posts/${encodeURIComponent(safePostId)}/reaction`;
    const body: string = JSON.stringify({ value: safeValue });
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, body);
    this.threadDetailCache.clear();
    let likes: number = 0;
    let dislikes: number = 0;
    let reaction: string = safeValue;
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(resp.bodyText) as Record<string, Object | undefined>;
      if (typeof parsed['likes'] === 'number') {
        likes = parsed['likes'] as number;
      }
      if (typeof parsed['dislikes'] === 'number') {
        dislikes = parsed['dislikes'] as number;
      }
      if (typeof parsed['reaction'] === 'string') {
        reaction = parsed['reaction'] as string;
      }
    } catch (_err) {
      // Fallback to requested state
    }
    return { likes: likes, dislikes: dislikes, reaction: reaction };
  }

  /**
   * Loads verified report categories via `GET /api/reports/categories`.
   */
  async getReportCategories(): Promise<ReportCategory[]> {
    const url: string = `${PKU_BBS_ORIGIN}/api/reports/categories`;
    const bodyText: string = await this.httpClient.getJson(url);
    const out: ReportCategory[] = [];
    try {
      const parsed: Object = JSON.parse(bodyText) as Object;
      if (Array.isArray(parsed)) {
        for (let i = 0; i < parsed.length; i++) {
          const item: Record<string, Object | undefined> = parsed[i] as Record<string, Object | undefined>;
          const key: string = typeof item['key'] === 'string' ? (item['key'] as string).trim() : '';
          const label: string = typeof item['label'] === 'string' ? (item['label'] as string).trim() : key;
          if (key.length > 0) {
            out.push({ key: key, label: label });
          }
        }
      }
    } catch (_err) {
      SafeLogger.warn('Failed to parse report categories JSON');
    }
    return out;
  }

  /**
   * Submits a post report via verified `POST /api/reports`. Returns `true` if already reported.
   * ZERO automatic retries on POST.
   */
  async reportPost(postId: string, category: string, note: string): Promise<boolean> {
    const safePostId: string = postId.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    if (category.trim().length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Report category is required');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/reports`;
    const payload: Record<string, Object> = {
      'type': 'post',
      'objectId': safePostId,
      'category': category.trim(),
      'note': note.trim().substring(0, 200)
    };
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, JSON.stringify(payload));
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(resp.bodyText) as Record<string, Object | undefined>;
      return parsed['repeated'] === true;
    } catch (_err) {
      return false;
    }
  }

  /**
   * Reprints a post to another board via verified `POST /api/posts/<id>/reprint`.
   * ZERO automatic retries on POST.
   */
  async reprintPost(postId: string, targetBoard: string): Promise<string> {
    const safePostId: string = postId.trim();
    const safeBoard: string = targetBoard.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    if (safeBoard.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Target board cannot be empty');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/posts/${encodeURIComponent(safePostId)}/reprint`;
    const payload: Record<string, Object> = {
      'board': safeBoard,
      'submissionKey': ComposeFormatUtil.generateSubmissionKey()
    };
    const resp: BbsJsonPostResponse = await this.httpClient.postJson(url, JSON.stringify(payload));
    return this.extractLocationFromResponse(resp.bodyText);
  }

  /**
   * Lists personal corpus directories via verified `GET /api/corpus/nodes`.
   * Throws `AppError(UNKNOWN, 'NO_CORPUS')` if the user has not yet created a personal corpus.
   */
  async getCorpusDirectories(): Promise<CorpusDirectory[]> {
    const url: string = `${PKU_BBS_ORIGIN}/api/corpus/nodes`;
    let bodyText: string = '';
    try {
      bodyText = await this.httpClient.getJson(url);
    } catch (err) {
      if (err instanceof AppError && err.message.toLowerCase().includes('no_corpus')) {
        throw new AppError(AppErrorCode.UNKNOWN, 'NO_CORPUS');
      }
      throw err as Error;
    }
    const out: CorpusDirectory[] = [];
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(bodyText) as Record<string, Object | undefined>;
      const dirs: Object | undefined = parsed['directories'];
      if (Array.isArray(dirs)) {
        for (let i = 0; i < dirs.length; i++) {
          const d: Record<string, Object | undefined> = dirs[i] as Record<string, Object | undefined>;
          const idRaw: Object | undefined = d['id'];
          const id: string = typeof idRaw === 'string'
            ? idRaw
            : (typeof idRaw === 'number' ? `${idRaw}` : '');
          const pathStr: string = typeof d['path'] === 'string' ? (d['path'] as string).trim() : id;
          if (id.length > 0) {
            out.push({ id: id, path: pathStr });
          }
        }
      }
    } catch (_err) {
      SafeLogger.warn('Failed to parse corpus directories JSON');
    }
    return out;
  }

  /**
   * Adds a post to the user's personal corpus via verified `POST /api/corpus/nodes`.
   * ZERO automatic retries on POST.
   */
  async addPostToCorpus(postId: string, title: string, parentId: string): Promise<void> {
    const safePostId: string = postId.trim();
    if (!/^\d+$/.test(safePostId)) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Invalid post ID');
    }
    await this.ensureCsrfToken();
    const url: string = `${PKU_BBS_ORIGIN}/api/corpus/nodes`;
    const numericParent: number = /^\d+$/.test(parentId.trim()) ? parseInt(parentId.trim(), 10) : 0;
    const payload: Record<string, Object> = {
      'kind': 'text',
      'title': title.trim(),
      'parentId': numericParent > 0 ? numericParent : parentId.trim(),
      'sourcePostId': safePostId,
      'submissionKey': ComposeFormatUtil.generateSubmissionKey()
    };
    await this.httpClient.postJson(url, JSON.stringify(payload));
  }

  private async fetchHomeNetwork(key: string): Promise<HomeFeedData> {
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(PKU_BBS_HOME_URL);
    this.syncCsrfFromHtml(resp.html);
    const data: HomeFeedData = HomeFeedParser.parse(resp.html);
    const now: number = Date.now();
    this.homeCache.set(key, data, now);
    this.mergeIntoAllBoardsIndex(data.hotBoards);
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
    this.mergeIntoAllBoardsIndex(data.boards);
    this.saveToDiskAsync(key, 'boards', data, now);
    SafeLogger.info(
      `[DATA] Boards parsed: section=${trimmed || 'all'} zones=${data.zones.length} boards=${data.boards.length}`
    );
    return data;
  }

  async getCachedAllBoardsIndex(): Promise<BoardInfo[]> {
    if (this.allBoardsIndexMap.size > 0 && this.boardIndexSavedAt > 0) {
      return this.currentIndexedBoards();
    }
    const disk: CachedDataResult<BoardInfo[]> | null =
      await this.readFromDisk<BoardInfo[]>(this.boardIndexKey(), TTL_BOARD_INDEX_MS);
    if (disk !== null && disk.data.length > 0) {
      this.mergeIntoAllBoardsIndex(disk.data);
      this.boardIndexSavedAt = disk.savedAt;
    }
    return this.currentIndexedBoards();
  }

  async ensureAllBoardsIndex(
    onProgress?: (loaded: number, total: number, boards: BoardInfo[]) => void
  ): Promise<BoardInfo[]> {
    const existing: BoardInfo[] = await this.getCachedAllBoardsIndex();
    const isFresh: boolean = this.boardIndexSavedAt > 0 && (Date.now() - this.boardIndexSavedAt) < TTL_BOARD_INDEX_MS;
    if (isFresh && existing.length >= 100) {
      return existing;
    }
    if (this.inFlightBoardIndex !== null) {
      return this.inFlightBoardIndex;
    }
    const task: Promise<BoardInfo[]> = this.buildFullBoardIndex(onProgress);
    this.inFlightBoardIndex = task;
    try {
      return await task;
    } finally {
      this.inFlightBoardIndex = null;
    }
  }

  private async buildFullBoardIndex(
    onProgress?: (loaded: number, total: number, boards: BoardInfo[]) => void
  ): Promise<BoardInfo[]> {
    const rootDir: BoardDirectoryData = await this.getBoardDirectory('', false);
    this.mergeIntoAllBoardsIndex(rootDir.boards);
    const totalZones: number = Math.min(rootDir.zones.length, MAX_INDEX_ZONES);
    if (onProgress !== undefined) {
      onProgress(0, totalZones, this.currentIndexedBoards());
    }
    for (let i = 0; i < totalZones; i++) {
      const zSection: string = rootDir.zones[i].sectionParam;
      if (zSection.length === 0) {
        continue;
      }
      try {
        const zDir: BoardDirectoryData = await this.getBoardDirectory(zSection, false);
        this.mergeIntoAllBoardsIndex(zDir.boards);
      } catch (err) {
        SafeLogger.warn(`[DATA] Index zone ${zSection} warning: ${String(err)}`);
      }
      if (onProgress !== undefined) {
        onProgress(i + 1, totalZones, this.currentIndexedBoards());
      }
    }
    const finalBoards: BoardInfo[] = this.currentIndexedBoards();
    if (finalBoards.length > 0) {
      const now: number = Date.now();
      this.boardIndexSavedAt = now;
      this.saveToDiskAsync(this.boardIndexKey(), 'boards_index', finalBoards, now);
    }
    SafeLogger.info(`[DATA] Full board index ready: zones=${totalZones} totalBoards=${finalBoards.length}`);
    return finalBoards;
  }

  parseProfileFromHtml(html: string): UserProfileSummary | null {
    this.syncCsrfFromHtml(html);
    const profile: UserProfileSummary | null = UserProfileParser.parse(html);
    if (profile !== null) {
      const now: number = Date.now();
      this.profileCache.set(this.profileKey(), profile, now);
      this.saveToDiskAsync(this.profileKey(), 'profile', profile, now);
    }
    return profile;
  }

  async getCachedUserProfile(): Promise<CachedDataResult<UserProfileSummary> | null> {
    const key: string = this.profileKey();
    const l1: CacheEntry<UserProfileSummary> | null = this.profileCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_PROFILE_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<UserProfileSummary> | null =
      await this.readFromDisk<UserProfileSummary>(key, TTL_PROFILE_MS);
    if (l2 !== null) {
      this.profileCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getUserProfile(forceRefresh: boolean = false): Promise<UserProfileSummary | null> {
    if (!forceRefresh) {
      const cached: CachedDataResult<UserProfileSummary> | null = await this.getCachedUserProfile();
      if (cached !== null && cached.isFresh) {
        return cached.data;
      }
    }
    if (this.inFlightProfile !== null) {
      return this.inFlightProfile;
    }
    const task: Promise<UserProfileSummary | null> = (async (): Promise<UserProfileSummary | null> => {
      const resp: BbsHtmlResponse = await this.httpClient.getHtml(`${PKU_BBS_ORIGIN}/profile`);
      return this.parseProfileFromHtml(resp.html);
    })();
    this.inFlightProfile = task;
    try {
      return await task;
    } finally {
      this.inFlightProfile = null;
    }
  }

  async getCachedServerFavorites(): Promise<CachedDataResult<ServerFavoriteBoard[]> | null> {
    const key: string = this.serverFavsKey();
    const l1: CacheEntry<ServerFavoriteBoard[]> | null = this.serverFavsCache.get(key);
    if (l1 !== null) {
      return {
        data: l1.value,
        savedAt: l1.savedAt,
        isFresh: (Date.now() - l1.savedAt) < TTL_SERVER_FAVS_MS,
        source: 'l1'
      };
    }
    const l2: CachedDataResult<ServerFavoriteBoard[]> | null =
      await this.readFromDisk<ServerFavoriteBoard[]>(key, TTL_SERVER_FAVS_MS);
    if (l2 !== null) {
      this.serverFavsCache.set(key, l2.data, l2.savedAt);
    }
    return l2;
  }

  async getServerFavorites(forceRefresh: boolean = false): Promise<ServerFavoriteBoard[]> {
    const key: string = this.serverFavsKey();
    if (!forceRefresh) {
      const cached: CachedDataResult<ServerFavoriteBoard[]> | null = await this.getCachedServerFavorites();
      if (cached !== null && cached.isFresh) {
        return cached.data;
      }
    }
    if (this.inFlightServerFavs !== null) {
      return this.inFlightServerFavs;
    }
    const task: Promise<ServerFavoriteBoard[]> = (async (): Promise<ServerFavoriteBoard[]> => {
      const resp: BbsHtmlResponse = await this.httpClient.getHtml(`${PKU_BBS_ORIGIN}/favorites`);
      this.syncCsrfFromHtml(resp.html);
      const parsed: ServerFavoriteBoard[] = ServerFavoritesParser.parse(resp.html);
      const now: number = Date.now();
      this.serverFavsCache.set(key, parsed, now);
      this.saveToDiskAsync(key, 'server_favorites', parsed, now);
      const toIndex: BoardInfo[] = [];
      for (let i = 0; i < parsed.length; i++) {
        toIndex.push({
          id: parsed[i].slug,
          slug: parsed[i].slug,
          name: parsed[i].name,
          zoneId: '',
          zoneName: '',
          description: parsed[i].description
        });
      }
      this.mergeIntoAllBoardsIndex(toIndex);
      return parsed;
    })();
    this.inFlightServerFavs = task;
    try {
      return await task;
    } finally {
      this.inFlightServerFavs = null;
    }
  }

  async getNotificationsPage(
    filter: string = '',
    page: number = 1,
    forceRefresh: boolean = false
  ): Promise<NotificationsPage> {
    const safeFilter: string = filter.trim();
    const safePage: number = page > 0 ? Math.floor(page) : 1;
    const key: string = this.notificationsKey(safeFilter, safePage);
    if (!forceRefresh) {
      const l1: CacheEntry<NotificationsPage> | null = this.notificationsCache.get(key);
      if (l1 !== null && (Date.now() - l1.savedAt) < TTL_NOTIFICATIONS_MS) {
        return l1.value;
      }
    }
    const queryParts: string[] = [];
    if (safeFilter.length > 0) {
      queryParts.push(`filter=${encodeURIComponent(safeFilter)}`);
    }
    if (safePage > 1) {
      queryParts.push(`page=${safePage}`);
    }
    const url: string = queryParts.length > 0
      ? `${PKU_BBS_ORIGIN}/notifications?${queryParts.join('&')}`
      : `${PKU_BBS_ORIGIN}/notifications`;
    const resp: BbsHtmlResponse = await this.httpClient.getHtml(url);
    const parsed: NotificationsPage = NotificationsParser.parse(resp.html, safeFilter, safePage);
    const now: number = Date.now();
    this.notificationsCache.set(key, parsed, now);
    this.saveToDiskAsync(key, 'notifications', parsed, now);
    return parsed;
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
    this.syncCsrfFromHtml(resp.html);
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
    this.syncCsrfFromHtml(resp.html);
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
    this.profileCache.clear();
    this.serverFavsCache.clear();
    this.notificationsCache.clear();
    this.allBoardsIndexMap.clear();
    this.boardIndexSavedAt = 0;
    this.httpClient.clearCaches();
    if (this.diskCache !== null) {
      await this.diskCache.clearAll();
    }
  }
}
