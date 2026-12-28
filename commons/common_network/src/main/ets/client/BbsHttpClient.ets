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
import {
  M20ContractInspector,
  M20HtmlContractReport,
  M20JsContractReport
} from '../inspect/M20ContractInspector';
import { ConcurrencyGate, TokenBucket } from '../policy/RateLimiter';
import { HostAllowlist, PKU_BBS_HOME_URL, PKU_BBS_ORIGIN } from '../security/HostAllowlist';

export type VerifySessionOutcome = 'authenticated' | 'unauthenticated' | 'network_error';

export interface BbsHtmlResponse {
  requestedUrl: string;
  finalSanitizedUrl: string;
  statusCode: number;
  html: string;
  isLoginRedirect: boolean;
}

export interface BbsJsonPostResponse {
  statusCode: number;
  bodyText: string;
}

/**
 * Serializes a parsed RCP ResponseCookie into an RFC 6265 Set-Cookie string safe for
 * writing back into ArkWeb for https://bbs.pku.edu.cn. Enforces __Host- / __Secure- rules
 * and rejects cookies scoped outside bbs.pku.edu.cn. Never log the returned string.
 */
export function serializeResponseCookieForBbs(cookie: rcp.ResponseCookie): string {
  const name: string = cookie.name.trim();
  if (name.length === 0) {
    return '';
  }
  if (!HostAllowlist.isCookieDomainAllowedForBbs(cookie.domain)) {
    return '';
  }
  const lowerName: string = name.toLowerCase();
  const isHostPrefix: boolean = lowerName.startsWith('__host-');
  const isSecurePrefix: boolean = lowerName.startsWith('__secure-');
  const value: string = cookie.value !== undefined ? cookie.value : '';
  const parts: string[] = [`${name}=${value}`];

  if (cookie.path !== undefined && cookie.path.trim().length > 0) {
    parts.push(`Path=${cookie.path.trim()}`);
  } else if (isHostPrefix) {
    parts.push('Path=/');
  }

  if (!isHostPrefix && cookie.domain !== undefined && cookie.domain.trim().length > 0) {
    parts.push(`Domain=${cookie.domain.trim()}`);
  }

  if (cookie.maxAge !== undefined) {
    parts.push(`Max-Age=${cookie.maxAge}`);
  } else if (cookie.expires !== undefined && cookie.expires.trim().length > 0) {
    parts.push(`Expires=${cookie.expires.trim()}`);
  }

  if (cookie.isSecure === true || isHostPrefix || isSecurePrefix) {
    parts.push('Secure');
  }
  if (cookie.httpOnly === true) {
    parts.push('HttpOnly');
  }
  if (cookie.sameSite !== undefined && cookie.sameSite.trim().length > 0) {
    parts.push(`SameSite=${cookie.sameSite.trim()}`);
  }

  return parts.join('; ');
}

function readSetCookieHeaderRaw(headers: rcp.ResponseHeaders): string | string[] | undefined {
  const entries: Array<[string, string | string[] | undefined]> = Object.entries(headers);
  for (let i = 0; i < entries.length; i++) {
    const entry: [string, string | string[] | undefined] = entries[i];
    if (entry[0].toLowerCase() === 'set-cookie') {
      return entry[1];
    }
  }
  return undefined;
}

/**
 * Extracts all Set-Cookie header lines from an RCP response for writeback to ArkWeb.
 * Avoids comma-splitting folded header strings when response.cookies holds parsed entries.
 */
export function extractSetCookieLinesForBbs(response: rcp.Response): string[] {
  const rawHeader: string | string[] | undefined = readSetCookieHeaderRaw(response.headers);
  if (Array.isArray(rawHeader)) {
    const collected: string[] = [];
    for (let i = 0; i < rawHeader.length; i++) {
      const trimmed: string = rawHeader[i].trim();
      if (trimmed.length > 0) {
        collected.push(trimmed);
      }
    }
    if (collected.length > 0) {
      return collected;
    }
  } else if (typeof rawHeader === 'string' && rawHeader.trim().length > 0) {
    if (response.cookies === undefined || response.cookies.length <= 1) {
      return [rawHeader.trim()];
    }
  }

  const parsedCookies: rcp.ResponseCookie[] | undefined = response.cookies;
  if (parsedCookies !== undefined && parsedCookies.length > 0) {
    const serialized: string[] = [];
    for (let i = 0; i < parsedCookies.length; i++) {
      const line: string = serializeResponseCookieForBbs(parsedCookies[i]);
      if (line.length > 0) {
        serialized.push(line);
      }
    }
    return serialized;
  }

  return [];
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

    SafeLogger.debug(`RCP ${context.request.method} ${sanitizeUrlForLog(targetUrl)} cookieAttached=${cookieHeader.length > 0}`);
    const response: rcp.Response = await next.handle(context);
    const effective: string = response.effectiveUrl ? response.effectiveUrl.toString() : targetUrl;
    if (HostAllowlist.isBbsCookieHost(effective)) {
      const setCookieLines: string[] = extractSetCookieLinesForBbs(response);
      if (setCookieLines.length > 0) {
        this.cookieManager.applySetCookieHeaders(setCookieLines, PKU_BBS_ORIGIN);
      }
    }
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
  private csrfToken: string = '';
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

  peekPrefetchedHomeHtml(maxAgeMs: number = 30000): string {
    if (this.prefetchedHomeHtml.length === 0) {
      return '';
    }
    const age: number = Date.now() - this.prefetchedHomeAt;
    if (age > maxAgeMs) {
      return '';
    }
    return this.prefetchedHomeHtml;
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

  setCsrfToken(token: string): void {
    const trimmed: string = token.trim();
    if (trimmed.length > 0) {
      this.csrfToken = trimmed;
    }
  }

  hasCsrfToken(): boolean {
    return this.csrfToken.length > 0;
  }

  clearCaches(): void {
    this.prefetchedHomeHtml = '';
    this.prefetchedHomeAt = 0;
    this.csrfToken = '';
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
    const rawHeader: string | string[] | undefined = readSetCookieHeaderRaw(response.headers);
    if (rawHeader !== undefined) {
      const headerNames: string[] = HostAllowlist.extractSetCookieNames(rawHeader);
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
   * Distinguishes explicit login redirect from transient network/offline errors.
   */
  async verifyAuthenticatedHome(): Promise<VerifySessionOutcome> {
    if (!this.cookieManager.hasCookies()) {
      this.cookieManager.markUnauthenticated();
      return 'unauthenticated';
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
        SafeLogger.info(`[AUTH] Verify /home: HTTP ${response.statusCode} final=${sanitizedFinal} authed=true`);
        return 'authenticated';
      }
      if (sanitizedFinal.includes('/login')) {
        this.cookieManager.markUnauthenticated();
        this.prefetchedHomeHtml = '';
        this.prefetchedHomeAt = 0;
        SafeLogger.info(`[AUTH] Verify /home: HTTP ${response.statusCode} final=${sanitizedFinal} authed=false`);
        return 'unauthenticated';
      }
      SafeLogger.warn(`[AUTH] Verify /home unexpected HTTP ${response.statusCode} final=${sanitizedFinal}`);
      return 'network_error';
    } catch (err) {
      SafeLogger.warn(`[AUTH] Verify /home failed: ${String(err)}`);
      return 'network_error';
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

  private logM20List(label: string, items: string[]): void {
    const chunkMax: number = 460;
    let chunk: string = '';
    for (let i = 0; i < items.length; i++) {
      const nextItem: string = items[i];
      if (chunk.length === 0) {
        chunk = nextItem;
      } else if (chunk.length + nextItem.length + 3 > chunkMax) {
        SafeLogger.info(`[M20] ${label}: ${chunk}`);
        chunk = nextItem;
      } else {
        chunk = `${chunk} | ${nextItem}`;
      }
    }
    if (chunk.length > 0) {
      SafeLogger.info(`[M20] ${label}: ${chunk}`);
    } else {
      SafeLogger.info(`[M20] ${label}: (none)`);
    }
  }

  private async getStaticScript(url: string, maxBytes: number = 2 * 1024 * 1024): Promise<string> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    const rel: string = url.startsWith(PKU_BBS_ORIGIN) ? url.substring(PKU_BBS_ORIGIN.length) : '';
    if (!rel.startsWith('/_nuxt/')) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only /_nuxt/ static scripts allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const req: rcp.Request = new rcp.Request(url, 'GET');
      const response: rcp.Response = await this.session.fetch(req);
      if (response.statusCode !== 200) {
        throw new AppError(AppErrorCode.UNKNOWN, `Script HTTP ${response.statusCode}`, response.statusCode);
      }
      const byteLength: number = response.body ? response.body.byteLength : 0;
      if (byteLength > maxBytes) {
        SafeLogger.warn(`[M20] Skipping oversized script ${sanitizeUrlForLog(url)} bytes=${byteLength}`);
        return '';
      }
      const bodyStr: string | null = response.toString();
      return bodyStr !== null ? bodyStr : '';
    } finally {
      this.gate.release();
    }
  }

  private logM20HtmlReport(report: M20HtmlContractReport): void {
    const p: string = report.pageLabel.toUpperCase();
    this.logM20List(`${p}_META_TOKENS`, report.metaTokenNames);
    this.logM20List(`${p}_FORMS`, report.forms);
    this.logM20List(`${p}_P1_ROUTES`, report.p1Routes);
    this.logM20List(`${p}_CHUNKS`, report.nuxtChunks);
    this.logM20List(`${p}_NUXT_KEYS`, report.nuxtKeys);
    this.logM20List(`${p}_NUXT_SECTIONS`, report.nuxtSections);
    for (let i = 0; i < report.skeletons.length; i++) {
      SafeLogger.info(`[M20] ${p}_SKEL[${i}]: ${report.skeletons[i]}`);
    }
  }

  /**
   * Strictly GET-only Phase 2 M2.0 / M2.0b discovery spike.
   * ZERO POST/PUT/DELETE/PATCH requests are ever issued.
   * Logs redacted contract schemas only (no cookies, CSRF values, usernames, or post/mail text).
   */
  async runM20ReadOnlySpike(): Promise<string> {
    SafeLogger.info('[M20] START read-only contract discovery M2.0b (GET only)');
    const entryChunkSet: Set<string> = new Set<string>();
    const homeChunkSet: Set<string> = new Set<string>();
    const pageUniqueChunkSet: Set<string> = new Set<string>();
    const allChunkSet: Set<string> = new Set<string>();
    let pagesInspected: number = 0;
    let firstTopicPath: string = '';
    let firstMailPath: string = '';
    let firstReplyPath: string = '';
    let firstNewTopicPath: string = '/boards/CampusInfo/new';

    const collectChunks = (rep: M20HtmlContractReport, isHome: boolean): void => {
      for (let i = 0; i < rep.entryChunks.length; i++) {
        entryChunkSet.add(rep.entryChunks[i]);
      }
      for (let i = 0; i < rep.nuxtChunks.length; i++) {
        const c: string = rep.nuxtChunks[i];
        allChunkSet.add(c);
        if (isHome) {
          homeChunkSet.add(c);
        } else if (!homeChunkSet.has(c)) {
          pageUniqueChunkSet.add(c);
        }
      }
    };

    const inspectPage = async (label: string, url: string, isHome: boolean = false): Promise<M20HtmlContractReport | null> => {
      try {
        const resp: BbsHtmlResponse = await this.getHtml(url);
        const rep: M20HtmlContractReport = M20ContractInspector.inspectHtmlContracts(resp.html, label);
        this.logM20HtmlReport(rep);
        collectChunks(rep, isHome);
        pagesInspected++;
        return rep;
      } catch (err) {
        SafeLogger.warn(`[M20] Page ${label} failed: ${String(err)}`);
        return null;
      }
    };

    const homeRep: M20HtmlContractReport | null = await inspectPage('home', PKU_BBS_HOME_URL, true);
    if (homeRep !== null) {
      firstTopicPath = homeRep.firstTopicSamplePath;
      firstMailPath = homeRep.firstMailSamplePath;
    }

    await inspectPage('favorites', `${PKU_BBS_ORIGIN}/favorites`);
    const boardRep: M20HtmlContractReport | null = await inspectPage('board', `${PKU_BBS_ORIGIN}/boards/CampusInfo`);
    if (boardRep !== null && boardRep.firstNewTopicSamplePath.length > 0) {
      firstNewTopicPath = boardRep.firstNewTopicSamplePath;
    }

    if (firstTopicPath.length > 0) {
      const topicUrl: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, firstTopicPath);
      if (topicUrl !== null) {
        const topicRep: M20HtmlContractReport | null = await inspectPage('topic', topicUrl);
        if (topicRep !== null && topicRep.firstReplySamplePath.length > 0) {
          firstReplyPath = topicRep.firstReplySamplePath;
        }
      }
    }
    if (firstMailPath.length > 0) {
      const mailUrl: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, firstMailPath);
      if (mailUrl !== null) {
        await inspectPage('mail', mailUrl);
      }
    }
    const newUrl: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, firstNewTopicPath);
    if (newUrl !== null) {
      await inspectPage('new_topic', newUrl);
    }
    if (firstReplyPath.length > 0) {
      const replyUrl: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, firstReplyPath);
      if (replyUrl !== null) {
        await inspectPage('reply', replyUrl);
      }
    }

    // Prioritize: (1) <script src> entry chunks, (2) page-unique chunks from new/reply/favorites/notifications/topic/board, (3) remaining
    const MAX_SCAN_CHUNKS: number = 18;
    const chunkList: string[] = [];
    const seenChunk: Set<string> = new Set<string>();
    const pushChunk = (c: string): void => {
      if (chunkList.length < MAX_SCAN_CHUNKS && c.length > 0 && !seenChunk.has(c)) {
        seenChunk.add(c);
        chunkList.push(c);
      }
    };
    entryChunkSet.forEach((c: string) => pushChunk(c));
    pageUniqueChunkSet.forEach((c: string) => pushChunk(c));
    allChunkSet.forEach((c: string) => pushChunk(c));

    SafeLogger.info(
      `[M20] CHUNK_PLAN entries=${entryChunkSet.size} pageUnique=${pageUniqueChunkSet.size} total=${allChunkSet.size} scanning=${chunkList.length}`
    );

    let chunksScanned: number = 0;
    const allJsApis: Set<string> = new Set<string>();
    const allJsClues: Set<string> = new Set<string>();

    for (let i = 0; i < chunkList.length; i++) {
      const chunkPath: string = chunkList[i];
      const scriptUrl: string = `${PKU_BBS_ORIGIN}${chunkPath}`;
      try {
        const jsText: string = await this.getStaticScript(scriptUrl);
        if (jsText.length === 0) {
          continue;
        }
        chunksScanned++;
        const jsRep: M20JsContractReport = M20ContractInspector.inspectJsBundleContracts(jsText, chunkPath);
        if (jsRep.apiEndpoints.length > 0 || jsRep.writeClues.length > 0) {
          SafeLogger.info(`[M20] JS_BUNDLE ${jsRep.bundlePath} size=${jsText.length} apis=${jsRep.apiEndpoints.length} clues=${jsRep.writeClues.length}`);
        }
        for (let j = 0; j < jsRep.apiEndpoints.length; j++) {
          allJsApis.add(jsRep.apiEndpoints[j]);
        }
        for (let j = 0; j < jsRep.writeClues.length; j++) {
          allJsClues.add(jsRep.writeClues[j]);
        }
      } catch (err) {
        SafeLogger.warn(`[M20] Script ${chunkPath} failed: ${String(err)}`);
      }
    }

    const apiArr: string[] = [];
    allJsApis.forEach((a: string) => {
      apiArr.push(a);
    });
    apiArr.sort();
    const clueArr: string[] = [];
    allJsClues.forEach((c: string) => {
      clueArr.push(c);
    });
    clueArr.sort();

    this.logM20List('JS_API', apiArr.slice(0, 100));
    this.logM20List('JS_WRITE', clueArr.slice(0, 60));
    const summary: string =
      `GET-only M2.0b spike complete.\n` +
      `Pages inspected: ${pagesInspected} | Chunks scanned: ${chunksScanned}/${allChunkSet.size}\n` +
      `JS API endpoints: ${apiArr.length} | Write/CSRF clues: ${clueArr.length}\n` +
      `New/Reply scanned: ${newUrl !== null ? 'yes' : 'no'}/${firstReplyPath.length > 0 ? 'yes' : 'no'} (see hilog [M20])`;
    SafeLogger.info(
      `[M20] DONE pages=${pagesInspected} chunks=${chunksScanned} apis=${apiArr.length} clues=${clueArr.length}`
    );
    return summary;
  }

  private extractSafeApiErrorMessage(bodyText: string, statusCode: number): string {
    try {
      if (bodyText.trim().startsWith('{')) {
        const parsed: Record<string, Object | undefined> = JSON.parse(bodyText) as Record<string, Object | undefined>;
        const msgRaw: Object | undefined = parsed['statusMessage'] !== undefined ? parsed['statusMessage'] : parsed['message'];
        if (typeof msgRaw === 'string' && msgRaw.trim().length > 0) {
          const clean: string = msgRaw.trim();
          return clean.length > 120 ? clean.substring(0, 120) : clean;
        }
      }
    } catch (_err) {
      // Fallback to generic status error
    }
    return `HTTP ${statusCode}`;
  }

  /**
   * Executes an authenticated JSON GET strictly scoped to https://bbs.pku.edu.cn.
   * Respects concurrency semaphore & rate limiter; never logs cookies or private payloads.
   */
  async getJson(url: string): Promise<string> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const headers: rcp.RequestHeaders = {
        'accept': 'application/json'
      };
      const req: rcp.Request = new rcp.Request(url, 'GET', headers);
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;
      const bodyStr: string | null = response.toString();
      const bodyText: string = bodyStr !== null ? bodyStr : '';
      SafeLogger.info(
        `[HTTP] GET ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs}`
      );
      if (response.statusCode === 401) {
        this.cookieManager.markUnauthenticated();
        throw new AppError(AppErrorCode.SESSION_EXPIRED, 'Session expired', 401);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Upstream rate limit reached', 429);
      }
      if (response.statusCode >= 500) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw new AppError(AppErrorCode.UNKNOWN, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      return bodyText;
    } finally {
      this.gate.release();
    }
  }

  /**
   * Executes an authenticated JSON POST strictly scoped to https://bbs.pku.edu.cn.
   * ZERO automatic retries to prevent duplicate posts/actions.
   * NEVER logs request payload, title, body, cookies, or CSRF token values.
   */
  async postJson(url: string, payloadJson: string): Promise<BbsJsonPostResponse> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const headers: rcp.RequestHeaders = {
        'content-type': 'application/json',
        'accept': 'application/json'
      };
      if (this.csrfToken.length > 0) {
        headers['x-csrf-token'] = this.csrfToken;
      }
      const req: rcp.Request = new rcp.Request(url, 'POST', headers, payloadJson);
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;
      const bodyStr: string | null = response.toString();
      const bodyText: string = bodyStr !== null ? bodyStr : '';
      SafeLogger.info(
        `[HTTP] POST ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs}`
      );
      if (response.statusCode === 401) {
        this.cookieManager.markUnauthenticated();
        throw new AppError(AppErrorCode.SESSION_EXPIRED, 'Session expired', 401);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Upstream rate limit reached', 429);
      }
      if (response.statusCode >= 500) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw new AppError(AppErrorCode.UNKNOWN, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      return {
        statusCode: response.statusCode,
        bodyText: bodyText
      };
    } finally {
      this.gate.release();
    }
  }

  /**
   * Executes an authenticated multipart/form-data POST strictly scoped to https://bbs.pku.edu.cn.
   * ZERO automatic retries to prevent duplicate uploads.
   * NEVER logs file bytes, cookies, or CSRF token values.
   */
  async postMultipart(
    url: string,
    targetJson: string,
    uploadKey: string,
    remoteFileName: string,
    contentType: string,
    fileBytes: ArrayBuffer
  ): Promise<BbsJsonPostResponse> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const headers: rcp.RequestHeaders = {
        'accept': 'application/json, text/plain, */*',
        'origin': PKU_BBS_ORIGIN,
        'referer': PKU_BBS_HOME_URL
      };
      if (this.csrfToken.length > 0) {
        headers['x-csrf-token'] = this.csrfToken;
      }
      const formFields: rcp.MultipartFormFields = {
        'target': targetJson,
        'uploadKey': uploadKey,
        'file': {
          remoteFileName: remoteFileName,
          contentType: contentType,
          contentOrPath: { content: fileBytes }
        }
      };
      const form: rcp.MultipartForm = new rcp.MultipartForm(formFields);
      const req: rcp.Request = new rcp.Request(url, 'POST', headers, form);
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;
      const bodyStr: string | null = response.toString();
      const bodyText: string = bodyStr !== null ? bodyStr : '';
      SafeLogger.info(
        `[HTTP] POST-MULTIPART ${sanitizeUrlForLog(url)} status=${response.statusCode} bytes=${fileBytes.byteLength} ms=${durationMs}`
      );
      if (response.statusCode === 401) {
        this.cookieManager.markUnauthenticated();
        throw new AppError(AppErrorCode.SESSION_EXPIRED, 'Session expired', 401);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Upstream rate limit reached', 429);
      }
      if (response.statusCode >= 500) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw new AppError(AppErrorCode.UNKNOWN, this.extractSafeApiErrorMessage(bodyText, response.statusCode), response.statusCode);
      }
      return {
        statusCode: response.statusCode,
        bodyText: bodyText
      };
    } finally {
      this.gate.release();
    }
  }

  /**
   * Executes an authenticated DELETE strictly scoped to https://bbs.pku.edu.cn.
   * ZERO automatic retries; never logs cookies or CSRF token values.
   */
  async deleteRequest(url: string): Promise<void> {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only https://bbs.pku.edu.cn is allowed');
    }
    await this.gate.acquire();
    try {
      await this.bucket.consume();
      const startMs: number = Date.now();
      const headers: rcp.RequestHeaders = {
        'accept': 'application/json, text/plain, */*',
        'origin': PKU_BBS_ORIGIN,
        'referer': PKU_BBS_HOME_URL
      };
      if (this.csrfToken.length > 0) {
        headers['x-csrf-token'] = this.csrfToken;
      }
      const req: rcp.Request = new rcp.Request(url, 'DELETE', headers);
      const response: rcp.Response = await this.session.fetch(req);
      const durationMs: number = Date.now() - startMs;
      SafeLogger.info(
        `[HTTP] DELETE ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs}`
      );
      if (response.statusCode === 401) {
        this.cookieManager.markUnauthenticated();
        throw new AppError(AppErrorCode.SESSION_EXPIRED, 'Session expired', 401);
      }
      if (response.statusCode === 429) {
        throw new AppError(AppErrorCode.RATE_LIMITED, 'Upstream rate limit reached', 429);
      }
      if (response.statusCode >= 500) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, `HTTP ${response.statusCode}`, response.statusCode);
      }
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

  /**
   * Executes a cookie-free HTTPS GET strictly for free public translation endpoints.
   * NEVER attaches PKU BBS cookies and NEVER logs query strings containing user text.
   */
  async getText(url: string): Promise<string> {
    if (!url.toLowerCase().startsWith('https://')) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only HTTPS URLs are allowed');
    }
    const headers: rcp.RequestHeaders = {
      'accept': 'application/json, text/plain, */*'
    };
    const startMs: number = Date.now();
    const req: rcp.Request = new rcp.Request(url, 'GET', headers);
    const response: rcp.Response = await this.session.fetch(req);
    const durationMs: number = Date.now() - startMs;
    SafeLogger.info(`[TRANS] GET ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs}`);
    if (response.statusCode === 429) {
      throw new AppError(AppErrorCode.RATE_LIMITED, 'Translation rate limited', 429);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw new AppError(AppErrorCode.UPSTREAM_SERVER, `Translation HTTP ${response.statusCode}`, response.statusCode);
    }
    const bodyStr: string | null = response.toString();
    return bodyStr !== null ? bodyStr : '';
  }

  /**
   * Executes a cookie-free HTTPS JSON POST strictly for pluggable external translation services.
   * NEVER attaches PKU BBS cookies and NEVER logs Authorization headers, API keys, or payloads.
   */
  async postJson(url: string, payloadJson: string, extraHeaders: Record<string, string>): Promise<string> {
    if (!url.toLowerCase().startsWith('https://')) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Only HTTPS URLs are allowed');
    }
    const headers: rcp.RequestHeaders = {
      'content-type': 'application/json',
      'accept': 'application/json'
    };
    const keys: string[] = Object.keys(extraHeaders);
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i];
      headers[k] = extraHeaders[k];
    }
    const startMs: number = Date.now();
    const req: rcp.Request = new rcp.Request(url, 'POST', headers, payloadJson);
    const response: rcp.Response = await this.session.fetch(req);
    const durationMs: number = Date.now() - startMs;
    SafeLogger.info(`[TRANS] POST ${sanitizeUrlForLog(url)} status=${response.statusCode} ms=${durationMs}`);
    if (response.statusCode === 401 || response.statusCode === 403) {
      throw new AppError(AppErrorCode.UNKNOWN, `Translation auth HTTP ${response.statusCode}`, response.statusCode);
    }
    if (response.statusCode === 429) {
      throw new AppError(AppErrorCode.RATE_LIMITED, 'Translation rate limited', 429);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw new AppError(AppErrorCode.UPSTREAM_SERVER, `Translation HTTP ${response.statusCode}`, response.statusCode);
    }
    const bodyStr: string | null = response.toString();
    return bodyStr !== null ? bodyStr : '';
  }

  getSession(): rcp.Session {
    return this.session;
  }

  close(): void {
    this.session.close();
  }
}
