import { rcp } from '@kit.RemoteCommunicationKit';
import {
  AppError,
  AppErrorCode,
  M02StructureReport,
  ProbeDetectedKind,
  SafeLogger,
  SpikeProbeResult,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import { SessionCookieManager } from '../cookie/SessionCookieManager';
import { HtmlStructureInspector, StructureInspectMeta } from '../inspect/HtmlStructureInspector';
import { ConcurrencyGate, TokenBucket } from '../policy/RateLimiter';
import { HostAllowlist, PKU_BBS_HOME_URL } from '../security/HostAllowlist';

export interface BbsHtmlResponse {
  requestedUrl: string;
  finalSanitizedUrl: string;
  statusCode: number;
  html: string;
  isLoginRedirect: boolean;
}

class BbsCookieAndRedactionInterceptor implements rcp.Interceptor {
  private readonly cookieManager: SessionCookieManager;

  constructor(cookieManager: SessionCookieManager) {
    this.cookieManager = cookieManager;
  }

  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    const targetUrl: string = context.request.url.toString();
    if (!HostAllowlist.isBbsCookieHost(targetUrl)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Blocked non-allowlisted host in BbsHttpClient');
    }

    const cookieHeader: string = this.cookieManager.getCookieHeaderForUrl(targetUrl);
    if (cookieHeader.length > 0) {
      const headers: rcp.RequestHeaders = context.request.headers ? context.request.headers : {};
      headers['cookie'] = cookieHeader;
      context.request.headers = headers;
    }

    SafeLogger.debug(`RCP GET ${sanitizeUrlForLog(targetUrl)} cookieAttached=${cookieHeader.length > 0}`);
    const response: rcp.Response = await next.handle(context);
    const effective: string = response.effectiveUrl ? response.effectiveUrl.toString() : targetUrl;
    SafeLogger.debug(`RCP RESP ${response.statusCode} ${sanitizeUrlForLog(effective)}`);
    return response;
  }
}

const MAX_IMAGE_CACHE_BYTES: number = 24 * 1024 * 1024;
const MAX_IMAGE_CACHE_ENTRIES: number = 40;
const DEFAULT_MAX_IMAGE_BYTES: number = 15 * 1024 * 1024;

/**
 * Authenticated PKU BBS HTTP client strictly scoped to https://bbs.pku.edu.cn.
 * Uses separate RCP sessions & gates for HTML vs. images so large photo downloads
 * never starve page navigation.
 */
export class BbsHttpClient {
  private readonly cookieManager: SessionCookieManager;
  private readonly session: rcp.Session;
  private readonly imageSession: rcp.Session;
  private readonly gate: ConcurrencyGate;
  private readonly imageGate: ConcurrencyGate;
  private readonly bucket: TokenBucket;
  private readonly imageBucket: TokenBucket;
  private prefetchedHomeHtml: string = '';
  private prefetchedHomeAt: number = 0;
  private readonly imageByteCache: Map<string, ArrayBuffer> = new Map<string, ArrayBuffer>();
  private imageCacheBytes: number = 0;
  private readonly inFlightBytes: Map<string, Promise<ArrayBuffer>> = new Map<string, Promise<ArrayBuffer>>();

  constructor(cookieManager: SessionCookieManager) {
    this.cookieManager = cookieManager;
    this.gate = new ConcurrencyGate(3);
    this.imageGate = new ConcurrencyGate(2);
    this.bucket = new TokenBucket(4, 2);
    this.imageBucket = new TokenBucket(6, 4);
    const config: rcp.SessionConfiguration = {
      interceptors: [new BbsCookieAndRedactionInterceptor(cookieManager)],
      headers: {
        'accept': 'text/html,application/json;q=0.9,*/*;q=0.8',
        'accept-language': 'zh-CN,zh;q=0.9'
      },
      connectionConfiguration: {
        maxConnectionsPerHost: 6,
        maxTotalConnections: 12
      },
      requestConfiguration: {
        transfer: {
          timeout: {
            connectMs: 10000,
            transferMs: 15000
          }
        }
      }
    };
    this.session = rcp.createSession(config);

    const imageConfig: rcp.SessionConfiguration = {
      interceptors: [new BbsCookieAndRedactionInterceptor(cookieManager)],
      headers: {
        'accept': 'image/avif,image/webp,image/*,*/*;q=0.8',
        'accept-language': 'zh-CN,zh;q=0.9'
      },
      connectionConfiguration: {
        maxConnectionsPerHost: 4,
        maxTotalConnections: 8
      },
      requestConfiguration: {
        transfer: {
          timeout: {
            connectMs: 15000,
            transferMs: 45000
          }
        }
      }
    };
    this.imageSession = rcp.createSession(imageConfig);
  }

  cancelPendingImages(): void {
    try {
      this.imageSession.cancel();
    } catch (_err) {
      // Ignore cancellation errors on teardown
    }
  }

  /**
   * Returns single-use /home HTML captured during cold-start auth verification so
   * TopTenView does not issue a duplicate network fetch on startup.
   */
  consumePrefetchedHomeHtml(maxAgeMs: number = 30000): string {
    if (this.prefetchedHomeHtml.length === 0) {
      return '';
    }
    const age: number = Date.now() - this.prefetchedHomeAt;
    const html: string = this.prefetchedHomeHtml;
    this.prefetchedHomeHtml = '';
    this.prefetchedHomeAt = 0;
    if (age > maxAgeMs) {
      return '';
    }
    return html;
  }

  clearCaches(): void {
    this.prefetchedHomeHtml = '';
    this.prefetchedHomeAt = 0;
    this.imageByteCache.clear();
    this.imageCacheBytes = 0;
  }

  private detectKind(contentType: string): ProbeDetectedKind {
    const lower: string = contentType.toLowerCase();
    if (lower.includes('application/json') || lower.includes('+json')) {
      return 'json';
    }
    if (lower.includes('text/html') || lower.includes('xhtml')) {
      return 'html';
    }
    return 'other';
  }

  private readHeaderValue(headers: rcp.ResponseHeaders, targetName: string): string {
    const lowerTarget: string = targetName.toLowerCase();
    const entries: Array<[string, string | string[] | undefined]> = Object.entries(headers);
    for (let i = 0; i < entries.length; i++) {
      const entry: [string, string | string[] | undefined] = entries[i];
      if (entry[0].toLowerCase() === lowerTarget) {
        const val: string | string[] | undefined = entry[1];
        if (typeof val === 'string') {
          return val;
        }
        if (Array.isArray(val) && val.length > 0) {
          return val[0];
        }
      }
    }
    return '';
  }

  private extractResponseCookieNames(response: rcp.Response): string[] {
    const seen: Set<string> = new Set<string>();
    const parsedCookies: rcp.ResponseCookie[] | undefined = response.cookies;
    if (parsedCookies !== undefined) {
      for (let i = 0; i < parsedCookies.length; i++) {
        const name: string = parsedCookies[i].name.trim();
        if (name.length > 0) {
          seen.add(name);
        }
      }
    }
    const headerVal: string = this.readHeaderValue(response.headers, 'set-cookie');
    if (headerVal.length > 0) {
      const headerNames: string[] = HostAllowlist.extractSetCookieNames(headerVal);
      for (let i = 0; i < headerNames.length; i++) {
        seen.add(headerNames[i]);
      }
    }
    const names: string[] = [];
    seen.forEach((value: string) => {
      names.push(value);
    });
    names.sort();
    return names;
  }

  /**
   * Phase 0 M0.1 diagnostic probe: returns sanitized metadata only (no body text, no cookie values).
   */
  async probeGet(url: string): Promise<SpikeProbeResult> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const hadCookies: boolean = this.cookieManager.getCookieHeaderForUrl(url).length > 0;
      const req: rcp.Request = new rcp.Request(url, 'GET');
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;

      const contentType: string = this.readHeaderValue(response.headers, 'content-type');
      const setCookieNames: string[] = this.extractResponseCookieNames(response);
      const effectiveUrl: string = response.effectiveUrl ? response.effectiveUrl.toString() : url;
      const byteLength: number = response.body ? response.body.byteLength : 0;

      return {
        requestedUrl: sanitizeUrlForLog(url),
        finalSanitizedUrl: sanitizeUrlForLog(effectiveUrl),
        statusCode: response.statusCode,
        contentType: contentType,
        bodyByteLength: byteLength,
        detectedKind: this.detectKind(contentType),
        setCookieNames: setCookieNames,
        durationMs: durationMs,
        cookieHeaderAttached: hadCookies
      };
    } finally {
      this.gate.release();
    }
  }

  private logM02List(label: string, items: string[]): void {
    const chunkMax: number = 500;
    let chunk: string = '';
    for (let i = 0; i < items.length; i++) {
      const nextItem: string = items[i];
      if (chunk.length === 0) {
        chunk = nextItem;
      } else if (chunk.length + nextItem.length + 3 > chunkMax) {
        SafeLogger.info(`[M02] ${label}: ${chunk}`);
        chunk = nextItem;
      } else {
        chunk = `${chunk} | ${nextItem}`;
      }
    }
    if (chunk.length > 0) {
      SafeLogger.info(`[M02] ${label}: ${chunk}`);
    } else {
      SafeLogger.info(`[M02] ${label}: (none)`);
    }
  }

  /**
   * Verifies that current cookies genuinely access /home without redirecting to /login.
   * Needed because /login itself issues guest PHPSESSID + _Host-bbs_session cookies.
   */
  async verifyAuthenticatedHome(): Promise<boolean> {
    if (!this.cookieManager.hasCookies()) {
      this.cookieManager.markUnauthenticated();
      return false;
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const req: rcp.Request = new rcp.Request(PKU_BBS_HOME_URL, 'GET');
      const response: rcp.Response = await this.session.fetch(req);
      const effectiveUrl: string = response.effectiveUrl ? response.effectiveUrl.toString() : PKU_BBS_HOME_URL;
      const sanitizedFinal: string = sanitizeUrlForLog(effectiveUrl).toLowerCase();
      const isAuthed: boolean = response.statusCode === 200 && !sanitizedFinal.includes('/login');
      if (isAuthed) {
        this.cookieManager.markAuthenticated();
        const bodyStr: string | null = response.toString();
        if (bodyStr !== null && bodyStr.length > 0) {
          this.prefetchedHomeHtml = bodyStr;
          this.prefetchedHomeAt = Date.now();
        }
      } else {
        this.cookieManager.markUnauthenticated();
        this.prefetchedHomeHtml = '';
        this.prefetchedHomeAt = 0;
      }
      SafeLogger.info(`[AUTH] Verify /home: HTTP ${response.statusCode} final=${sanitizedFinal} authed=${isAuthed}`);
      return isAuthed;
    } catch (err) {
      SafeLogger.warn(`[AUTH] Verify /home failed: ${String(err)}`);
      return false;
    } finally {
      this.gate.release();
    }
  }

  /**
   * Fetches an authenticated BBS HTML page with strict host allowlist, rate limiting,
   * and login-redirect / HTTP error classification. Never logs response bodies or cookies.
   */
  async getHtml(url: string): Promise<BbsHtmlResponse> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const req: rcp.Request = new rcp.Request(url, 'GET');
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;
      const encoding: string = this.readHeaderValue(response.headers, 'content-encoding');
      const effectiveUrl: string = response.effectiveUrl ? response.effectiveUrl.toString() : url;
      const finalSanitized: string = sanitizeUrlForLog(effectiveUrl);
      const bodyStr: string | null = response.toString();
      const htmlText: string = bodyStr !== null ? bodyStr : '';
      SafeLogger.info(
        `[HTTP] GET ${finalSanitized} status=${response.statusCode} ms=${durationMs} bytes=${htmlText.length} enc=${encoding || 'none'}`
      );
      const lowerFinal: string = finalSanitized.toLowerCase();
      const isLoginRedirect: boolean = lowerFinal.includes('/login') ||
        htmlText.toLowerCase().includes('class="login-page');

      if (isLoginRedirect) {
        this.cookieManager.markUnauthenticated();
        throw new AppError(AppErrorCode.SESSION_EXPIRED, 'Session expired or redirected to login', response.statusCode);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Upstream rate limit reached', 429);
      }
      if (response.statusCode === 404) {
        throw new AppError(AppErrorCode.NOT_FOUND, 'BBS resource not found', 404);
      }
      if (response.statusCode >= 500) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, 'BBS server error', response.statusCode);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw new AppError(AppErrorCode.UNKNOWN, `Unexpected HTTP status ${response.statusCode}`, response.statusCode);
      }

      this.cookieManager.markAuthenticated();
      return {
        requestedUrl: sanitizeUrlForLog(url),
        finalSanitizedUrl: finalSanitized,
        statusCode: response.statusCode,
        html: htmlText,
        isLoginRedirect: false
      };
    } finally {
      this.gate.release();
    }
  }

  private storeImageInCache(url: string, buffer: ArrayBuffer): void {
    if (buffer.byteLength > MAX_IMAGE_CACHE_BYTES) {
      return;
    }
    const existing: ArrayBuffer | undefined = this.imageByteCache.get(url);
    if (existing !== undefined) {
      this.imageByteCache.delete(url);
      this.imageCacheBytes -= existing.byteLength;
    }
    while ((this.imageByteCache.size >= MAX_IMAGE_CACHE_ENTRIES ||
      this.imageCacheBytes + buffer.byteLength > MAX_IMAGE_CACHE_BYTES) && this.imageByteCache.size > 0) {
      const oldestKey: string | undefined = this.imageByteCache.keys().next().value;
      if (oldestKey === undefined) {
        break;
      }
      const oldestVal: ArrayBuffer | undefined = this.imageByteCache.get(oldestKey);
      this.imageByteCache.delete(oldestKey);
      if (oldestVal !== undefined) {
        this.imageCacheBytes -= oldestVal.byteLength;
      }
    }
    this.imageByteCache.set(url, buffer);
    this.imageCacheBytes += buffer.byteLength;
  }

  /**
   * Fetches authenticated binary bytes (e.g., /media/attachments/<num>) strictly from
   * https://bbs.pku.edu.cn with L1 byte LRU cache, in-flight dedup, and size guard.
   */
  async getBytes(url: string, maxBytes: number = DEFAULT_MAX_IMAGE_BYTES): Promise<ArrayBuffer> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    const cached: ArrayBuffer | undefined = this.imageByteCache.get(url);
    if (cached !== undefined) {
      this.imageByteCache.delete(url);
      this.imageByteCache.set(url, cached);
      return cached;
    }
    const pending: Promise<ArrayBuffer> | undefined = this.inFlightBytes.get(url);
    if (pending !== undefined) {
      return pending;
    }
    const task: Promise<ArrayBuffer> = this.fetchBytesNetwork(url, maxBytes);
    this.inFlightBytes.set(url, task);
    try {
      const bytes: ArrayBuffer = await task;
      this.storeImageInCache(url, bytes);
      return bytes;
    } finally {
      this.inFlightBytes.delete(url);
    }
  }

  private async fetchBytesNetwork(url: string, maxBytes: number): Promise<ArrayBuffer> {
    await this.imageGate.acquire();
    try {
      await this.imageBucket.consume();
      const startMs: number = Date.now();
      const req: rcp.Request = new rcp.Request(url, 'GET');
      const response: rcp.Response = await this.imageSession.fetch(req);
      const durationMs: number = Date.now() - startMs;
      if (response.statusCode === 404) {
        throw new AppError(AppErrorCode.NOT_FOUND, 'Attachment not found', 404);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Rate limited', 429);
      }
      if (response.statusCode !== 200) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, `Attachment HTTP ${response.statusCode}`, response.statusCode);
      }
      const body: ArrayBuffer | undefined = response.body;
      if (body === undefined || body.byteLength === 0) {
        throw new AppError(AppErrorCode.PARSE_ERROR, 'Empty attachment body');
      }
      if (body.byteLength > maxBytes) {
        throw new AppError(AppErrorCode.PARSE_ERROR, 'Attachment exceeds size limit');
      }
      SafeLogger.info(
        `[IMG] GET ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs} bytes=${body.byteLength}`
      );
      return body;
    } finally {
      this.imageGate.release();
    }
  }

  /**
   * Phase 0 M0.2 structural inspection: fetches a strictly allowlisted BBS URL
   * via rate-limited RCP, analyzes HTML & Nuxt structure without emitting any post text
   * or PII, and writes chunked redacted lines to hilog ([M02]).
   */
  async inspectStructure(url: string): Promise<M02StructureReport> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const req: rcp.Request = new rcp.Request(url, 'GET');
      const response: rcp.Response = await this.session.fetch(req);
      const contentType: string = this.readHeaderValue(response.headers, 'content-type');
      const effectiveUrl: string = response.effectiveUrl ? response.effectiveUrl.toString() : url;
      const byteLength: number = response.body ? response.body.byteLength : 0;
      const bodyStr: string | null = response.toString();
      const htmlText: string = bodyStr !== null ? bodyStr : '';

      const meta: StructureInspectMeta = {
        requestedUrl: url,
        finalUrl: effectiveUrl,
        statusCode: response.statusCode,
        contentType: contentType,
        bodyByteLength: byteLength
      };
      const report: M02StructureReport = HtmlStructureInspector.inspect(htmlText, meta);

      SafeLogger.info(
        `[M02] META HTTP ${report.statusCode} | ${report.finalSanitizedUrl} | ` +
        `${report.contentType} | bytes=${report.bodyByteLength} | loginRedirect=${report.isLoginRedirect} | ` +
        `nuxt=${report.hasNuxtData} (${report.nuxtDataByteLength}B)`
      );
      this.logM02List('ROUTES', report.uniqueRouteTemplates);
      this.logM02List('NON_BOARD_ROUTES', report.nonBoardRouteTemplates);
      this.logM02List('SCRIPTS', report.scriptSrcs);
      this.logM02List('API_HINTS', report.apiPatternHints);
      this.logM02List('NUXT_KEYS', report.nuxtTopKeys);
      this.logM02List('LANDMARKS', report.landmarkContainers);
      for (let i = 0; i < report.skeletonLines.length; i++) {
        SafeLogger.info(`[M02] SKEL[${i}]: ${report.skeletonLines[i]}`);
      }
      return report;
    } finally {
      this.gate.release();
    }
  }

  close(): void {
    this.imageSession.close();
    this.session.close();
  }
}

const MAX_EXT_IMAGE_CACHE_BYTES: number = 8 * 1024 * 1024;
const MAX_EXT_IMAGE_CACHE_ENTRIES: number = 30;

/**
 * Strictly cookie-free HTTP client reserved for external images and future translation providers.
 * Holds NO reference to SessionCookieManager — PKU BBS cookies can never leak through this client.
 */
export class UnauthenticatedHttpClient {
  private readonly session: rcp.Session;
  private readonly imageByteCache: Map<string, ArrayBuffer> = new Map<string, ArrayBuffer>();
  private imageCacheBytes: number = 0;
  private readonly inFlightBytes: Map<string, Promise<ArrayBuffer>> = new Map<string, Promise<ArrayBuffer>>();

  constructor() {
    this.session = rcp.createSession({
      headers: {
        'accept': 'image/avif,image/webp,image/*,*/*;q=0.8'
      },
      requestConfiguration: {
        transfer: {
          timeout: {
            connectMs: 15000,
            transferMs: 45000
          }
        }
      }
    });
  }

  private storeExtImage(url: string, buffer: ArrayBuffer): void {
    if (buffer.byteLength > MAX_EXT_IMAGE_CACHE_BYTES) {
      return;
    }
    const existing: ArrayBuffer | undefined = this.imageByteCache.get(url);
    if (existing !== undefined) {
      this.imageByteCache.delete(url);
      this.imageCacheBytes -= existing.byteLength;
    }
    while ((this.imageByteCache.size >= MAX_EXT_IMAGE_CACHE_ENTRIES ||
      this.imageCacheBytes + buffer.byteLength > MAX_EXT_IMAGE_CACHE_BYTES) && this.imageByteCache.size > 0) {
      const oldestKey: string | undefined = this.imageByteCache.keys().next().value;
      if (oldestKey === undefined) {
        break;
      }
      const oldestVal: ArrayBuffer | undefined = this.imageByteCache.get(oldestKey);
      this.imageByteCache.delete(oldestKey);
      if (oldestVal !== undefined) {
        this.imageCacheBytes -= oldestVal.byteLength;
      }
    }
    this.imageByteCache.set(url, buffer);
    this.imageCacheBytes += buffer.byteLength;
  }

  /**
   * Fetches external HTTPS image bytes strictly WITHOUT PKU BBS cookies.
   */
  async getBytes(url: string, maxBytes: number = DEFAULT_MAX_IMAGE_BYTES): Promise<ArrayBuffer> {
    if (!url.toLowerCase().startsWith('https://')) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only HTTPS image URLs are allowed');
    }
    const cached: ArrayBuffer | undefined = this.imageByteCache.get(url);
    if (cached !== undefined) {
      this.imageByteCache.delete(url);
      this.imageByteCache.set(url, cached);
      return cached;
    }
    const pending: Promise<ArrayBuffer> | undefined = this.inFlightBytes.get(url);
    if (pending !== undefined) {
      return pending;
    }
    const task: Promise<ArrayBuffer> = this.fetchExtBytes(url, maxBytes);
    this.inFlightBytes.set(url, task);
    try {
      const bytes: ArrayBuffer = await task;
      this.storeExtImage(url, bytes);
      return bytes;
    } finally {
      this.inFlightBytes.delete(url);
    }
  }

  private async fetchExtBytes(url: string, maxBytes: number): Promise<ArrayBuffer> {
    const req: rcp.Request = new rcp.Request(url, 'GET');
    const response: rcp.Response = await this.session.fetch(req);
    if (response.statusCode !== 200) {
      throw new AppError(AppErrorCode.UPSTREAM_SERVER, `External image HTTP ${response.statusCode}`, response.statusCode);
    }
    const body: ArrayBuffer | undefined = response.body;
    if (body === undefined || body.byteLength === 0 || body.byteLength > maxBytes) {
      throw new AppError(AppErrorCode.PARSE_ERROR, 'Invalid external image body');
    }
    return body;
  }

  clearCaches(): void {
    this.imageByteCache.clear();
    this.imageCacheBytes = 0;
  }

  private readContentType(headers: rcp.ResponseHeaders): string {
    const entries: Array<[string, string | string[] | undefined]> = Object.entries(headers);
    for (let i = 0; i < entries.length; i++) {
      const entry: [string, string | string[] | undefined] = entries[i];
      if (entry[0].toLowerCase() === 'content-type') {
        const val: string | string[] | undefined = entry[1];
        if (typeof val === 'string') {
          return val;
        }
        if (Array.isArray(val) && val.length > 0) {
          return val[0];
        }
      }
    }
    return '';
  }

  /**
   * Executes a strictly cookie-free GET probe to capture the unauthenticated/expired
   * response signature (HTTP status, redirect target, content-type, byte size).
   */
  async probeUnauthenticatedGet(url: string): Promise<SpikeProbeResult> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    const startMs: number = Date.now();
    const req: rcp.Request = new rcp.Request(url, 'GET');
    const response: rcp.Response = await this.session.fetch(req);
    const durationMs: number = Date.now() - startMs;
    const contentType: string = this.readContentType(response.headers);
    const lowerCt: string = contentType.toLowerCase();
    const kind: ProbeDetectedKind = lowerCt.includes('json') ? 'json' : (lowerCt.includes('html') ? 'html' : 'other');
    const effectiveUrl: string = response.effectiveUrl ? response.effectiveUrl.toString() : url;
    const byteLength: number = response.body ? response.body.byteLength : 0;

    SafeLogger.info(
      `[M02] UNAUTH HTTP ${response.statusCode} | final=${sanitizeUrlForLog(effectiveUrl)} | ` +
      `${contentType} | bytes=${byteLength}`
    );

    return {
      requestedUrl: sanitizeUrlForLog(url),
      finalSanitizedUrl: sanitizeUrlForLog(effectiveUrl),
      statusCode: response.statusCode,
      contentType: contentType,
      bodyByteLength: byteLength,
      detectedKind: kind,
      setCookieNames: [],
      durationMs: durationMs,
      cookieHeaderAttached: false
    };
  }

  getSession(): rcp.Session {
    return this.session;
  }

  close(): void {
    this.session.close();
  }
}
