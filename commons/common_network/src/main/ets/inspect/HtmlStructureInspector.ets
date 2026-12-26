import { M02StructureReport, sanitizeUrlForLog } from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '../security/HostAllowlist';

export interface StructureInspectMeta {
  requestedUrl: string;
  finalUrl: string;
  statusCode: number;
  contentType: string;
  bodyByteLength: number;
}

const MAX_ROUTES: number = 40;
const MAX_NON_BOARD_ROUTES: number = 40;
const MAX_SAMPLE_PATHS: number = 10;
const MAX_SCRIPTS: number = 20;
const MAX_API_HINTS: number = 25;
const MAX_LANDMARKS: number = 35;
const MAX_SKELETONS: number = 6;
const MAX_SKELETON_LEN: number = 500;
const MAX_NUXT_KEYS: number = 100;

const NUXT_DATA_REGEX: RegExp = /<script\b[^>]*\bid\s*=\s*["']__NUXT_DATA__["'][^>]*>([\s\S]*?)<\/script>/i;
const WINDOW_NUXT_REGEX: RegExp = /window\.__NUXT__\s*=/i;
const JSON_KEY_REGEX: RegExp = /"([A-Za-z_][A-Za-z0-9_]{1,32})"\s*:/g;

const LANDMARK_KEYWORDS: string[] = [
  'top', 'hot', 'board', 'zone', 'sec', 'thread', 'post', 'reply', 'floor',
  'list', 'item', 'card', 'nav', 'menu', 'search', 'page', 'content', 'main', 'feed', 'home'
];

const SENSITIVE_QUERY_KEYS: string[] = [
  'token', 'ticket', 'sid', 'key', 'auth', 'session', 'password', 'pwd', 'secret', 'phpsessid', 'skey'
];

const NUMERIC_SEGMENT_REGEX: RegExp = /^\d+$/;
const ATTR_URL_REGEX: RegExp = /\b(?:href|action|data-url)\s*=\s*["']([^"']+)["']/gi;
const SCRIPT_SRC_REGEX: RegExp = /<script\b[^>]*\bsrc\s*=\s*["']([^"']+)["'][^>]*>/gi;
const SCRIPT_BLOCK_REGEX: RegExp = /<script\b[^>]*>([\s\S]*?)<\/script>/gi;
const API_HINT_REGEX: RegExp = /["'`](\/(?:v2\/|api\/)[A-Za-z0-9_.\-\/?=&%]+|[A-Za-z0-9_./\-]+\.(?:php|json)(?:\?[A-Za-z0-9_=&%]*)?)["'`]/gi;
const TAG_WITH_ATTR_REGEX: RegExp = /<([a-z][a-z0-9-]*)\b([^>]*)>/gi;
const ID_ATTR_REGEX: RegExp = /\bid\s*=\s*["']([^"']+)["']/i;
const CLASS_ATTR_REGEX: RegExp = /\bclass\s*=\s*["']([^"']+)["']/i;
const TITLE_TAG_REGEX: RegExp = /<title\b[^>]*>([\s\S]*?)<\/title>/i;

function pushSortedUnique(set: Set<string>, limit: number): string[] {
  const arr: string[] = [];
  set.forEach((v: string) => {
    arr.push(v);
  });
  arr.sort();
  return arr.length > limit ? arr.slice(0, limit) : arr;
}

function maskQueryString(query: string): string {
  if (query.length === 0) {
    return '';
  }
  const parts: string[] = query.split('&');
  const maskedParts: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const part: string = parts[i].trim();
    if (part.length === 0) {
      continue;
    }
    const eqIdx: number = part.indexOf('=');
    if (eqIdx < 0) {
      maskedParts.push(part);
      continue;
    }
    const key: string = part.substring(0, eqIdx).trim();
    const val: string = part.substring(eqIdx + 1).trim();
    if (key.length === 0) {
      continue;
    }
    const placeholder: string = NUMERIC_SEGMENT_REGEX.test(val) ? '<num>' : (val.length > 0 ? '<val>' : '');
    maskedParts.push(placeholder.length > 0 ? `${key}=${placeholder}` : `${key}=`);
  }
  return maskedParts.length > 0 ? `?${maskedParts.join('&')}` : '';
}

function maskPathSegments(pathname: string): string {
  const segments: string[] = pathname.split('/');
  const masked: string[] = [];
  for (let i = 0; i < segments.length; i++) {
    const seg: string = segments[i];
    if (NUMERIC_SEGMENT_REGEX.test(seg)) {
      masked.push('<num>');
    } else {
      masked.push(seg);
    }
  }
  return masked.join('/');
}

function hasLandmarkKeyword(value: string): boolean {
  const lower: string = value.toLowerCase();
  for (let i = 0; i < LANDMARK_KEYWORDS.length; i++) {
    if (lower.includes(LANDMARK_KEYWORDS[i])) {
      return true;
    }
  }
  return false;
}

const SKIP_SKELETON_TOKENS: string[] = [
  'detail-list', 'search-box', 'history-result', 'keywords-result',
  'left-nav', 'top-nav', 'phone-menu', 'extend-menu'
];

const PRIORITY_SKELETON_TOKENS: string[] = [
  'big-ten', 'hot-boards', 'topic-block', 'page-content', 'board-list',
  'zone', 'thread', 'post-list', 'floor', 'reply', 'topic-list', 'post-card', 'post-body'
];

const PREFERRED_BOARD_SAMPLES: string[] = ['/boards/CampusInfo', '/boards/AcademicInfo'];

function containsAnyToken(value: string, tokens: string[]): boolean {
  const lower: string = value.toLowerCase();
  for (let i = 0; i < tokens.length; i++) {
    if (lower.includes(tokens[i])) {
      return true;
    }
  }
  return false;
}

function isIgnoredSamplePath(sample: string): boolean {
  const qIdx: number = sample.indexOf('?');
  const pathOnly: string = (qIdx >= 0 ? sample.substring(0, qIdx) : sample).toLowerCase();
  if (pathOnly === '' || pathOnly === '/' || pathOnly === '/home' ||
    pathOnly === '/login' || pathOnly === '/recovery' || pathOnly.startsWith('/auth/')) {
    return true;
  }
  return false;
}

function buildPrioritizedSamplePaths(templateToSample: Map<string, string>): string[] {
  const result: string[] = [];
  const seen: Set<string> = new Set<string>();
  const addSample = (sample: string): void => {
    if (result.length >= MAX_SAMPLE_PATHS || sample.length === 0 || seen.has(sample)) {
      return;
    }
    seen.add(sample);
    result.push(sample);
  };

  // 1. Always prioritize /boards first if discovered
  const boardsRoot: string | undefined = templateToSample.get('/boards');
  if (boardsRoot !== undefined) {
    addSample(boardsRoot);
  }

  // 2. Up to 5 distinct non-/boards/ paths (thread/post links, /favorites, search, etc.)
  const nonBoardCandidates: string[] = [];
  const boardSlugCandidates: string[] = [];
  templateToSample.forEach((sample: string, tpl: string) => {
    if (tpl === '/boards') {
      return;
    }
    if (tpl.startsWith('/boards/')) {
      boardSlugCandidates.push(sample);
    } else {
      nonBoardCandidates.push(sample);
    }
  });
  for (let i = 0; i < nonBoardCandidates.length && i < 5; i++) {
    addSample(nonBoardCandidates[i]);
  }

  // 3. Up to 4 /boards/<slug> paths (preferring CampusInfo / AcademicInfo first)
  let addedBoards: number = 0;
  for (let i = 0; i < PREFERRED_BOARD_SAMPLES.length && addedBoards < 4; i++) {
    const pref: string = PREFERRED_BOARD_SAMPLES[i];
    if (boardSlugCandidates.includes(pref)) {
      const before: number = result.length;
      addSample(pref);
      if (result.length > before) {
        addedBoards++;
      }
    }
  }
  for (let i = 0; i < boardSlugCandidates.length && addedBoards < 4; i++) {
    const before: number = result.length;
    addSample(boardSlugCandidates[i]);
    if (result.length > before) {
      addedBoards++;
    }
  }
  return result;
}

function isSensitiveQueryKey(key: string): boolean {
  const lower: string = key.toLowerCase();
  for (let i = 0; i < SENSITIVE_QUERY_KEYS.length; i++) {
    if (lower.includes(SENSITIVE_QUERY_KEYS[i])) {
      return true;
    }
  }
  return false;
}

/**
 * Pure, privacy-safe HTML structure analyzer for Phase 0 M0.2.
 * Never returns post text, usernames, cookies, or query parameter values.
 */
export class HtmlStructureInspector {
  static maskRouteTemplate(rawHref: string): string {
    const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, rawHref);
    if (resolved === null) {
      return '';
    }
    let rel: string = resolved;
    if (rel.startsWith(PKU_BBS_ORIGIN)) {
      rel = rel.substring(PKU_BBS_ORIGIN.length);
    }
    if (rel.length === 0) {
      rel = '/';
    }
    const hashIdx: number = rel.indexOf('#');
    if (hashIdx >= 0) {
      rel = rel.substring(0, hashIdx);
    }
    const qIdx: number = rel.indexOf('?');
    const pathPart: string = qIdx >= 0 ? rel.substring(0, qIdx) : rel;
    const queryPart: string = qIdx >= 0 ? rel.substring(qIdx + 1) : '';
    return `${maskPathSegments(pathPart)}${maskQueryString(queryPart)}`;
  }

  static sanitizeSamplePath(rawHref: string): string {
    const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, rawHref);
    if (resolved === null) {
      return '';
    }
    let rel: string = resolved;
    if (rel.startsWith(PKU_BBS_ORIGIN)) {
      rel = rel.substring(PKU_BBS_ORIGIN.length);
    }
    if (rel.length === 0 || rel === '/') {
      return '';
    }
    const hashIdx: number = rel.indexOf('#');
    if (hashIdx >= 0) {
      rel = rel.substring(0, hashIdx);
    }
    const lowerRel: string = rel.toLowerCase();
    if (lowerRel.endsWith('.css') || lowerRel.endsWith('.js') || lowerRel.endsWith('.png') ||
      lowerRel.endsWith('.jpg') || lowerRel.endsWith('.jpeg') || lowerRel.endsWith('.gif') ||
      lowerRel.endsWith('.svg') || lowerRel.endsWith('.ico') || lowerRel.endsWith('.woff2')) {
      return '';
    }
    const qIdx: number = rel.indexOf('?');
    const pathPart: string = qIdx >= 0 ? rel.substring(0, qIdx) : rel;
    if (qIdx < 0) {
      return pathPart;
    }
    const queryPart: string = rel.substring(qIdx + 1);
    const pairs: string[] = queryPart.split('&');
    const kept: string[] = [];
    for (let i = 0; i < pairs.length; i++) {
      const pair: string = pairs[i].trim();
      const eqIdx: number = pair.indexOf('=');
      const key: string = eqIdx >= 0 ? pair.substring(0, eqIdx).trim() : pair;
      if (key.length > 0 && !isSensitiveQueryKey(key)) {
        kept.push(pair);
      }
    }
    return kept.length > 0 ? `${pathPart}?${kept.join('&')}` : pathPart;
  }

  static buildRedactedSkeleton(fragment: string): string {
    let out: string = '';
    let i: number = 0;
    const len: number = fragment.length;
    let lastWasText: boolean = false;
    while (i < len && out.length < MAX_SKELETON_LEN) {
      const ch: string = fragment.charAt(i);
      if (ch === '<') {
        const closeIdx: number = fragment.indexOf('>', i + 1);
        if (closeIdx < 0) {
          break;
        }
        const inner: string = fragment.substring(i + 1, closeIdx).trim();
        if (inner.startsWith('!--')) {
          i = closeIdx + 1;
          continue;
        }
        const isClosing: boolean = inner.startsWith('/');
        const tagBody: string = isClosing ? inner.substring(1).trim() : inner;
        const spaceIdx: number = tagBody.search(/\s/);
        const tagName: string = (spaceIdx >= 0 ? tagBody.substring(0, spaceIdx) : tagBody).toLowerCase();
        if (isClosing) {
          out += `</${tagName}>`;
        } else {
          let attrSummary: string = '';
          const idMatch: RegExpExecArray | null = ID_ATTR_REGEX.exec(tagBody);
          if (idMatch !== null) {
            attrSummary += ` id="${idMatch[1].substring(0, 32)}"`;
          }
          const clsMatch: RegExpExecArray | null = CLASS_ATTR_REGEX.exec(tagBody);
          if (clsMatch !== null) {
            attrSummary += ` class="${clsMatch[1].trim().replace(/\s+/g, ' ').substring(0, 40)}"`;
          }
          const hrefMatch: RegExpExecArray | null = /\bhref\s*=\s*["']([^"']+)["']/i.exec(tagBody);
          if (hrefMatch !== null) {
            const maskedHref: string = HtmlStructureInspector.maskRouteTemplate(hrefMatch[1]);
            if (maskedHref.length > 0) {
              attrSummary += ` href="${maskedHref.substring(0, 48)}"`;
            }
          }
          out += `<${tagName}${attrSummary}>`;
        }
        lastWasText = false;
        i = closeIdx + 1;
      } else {
        const nextTag: number = fragment.indexOf('<', i);
        const textChunk: string = (nextTag >= 0 ? fragment.substring(i, nextTag) : fragment.substring(i)).trim();
        if (textChunk.length > 0 && !lastWasText) {
          out += '[T]';
          lastWasText = true;
        }
        i = nextTag >= 0 ? nextTag : len;
      }
    }
    return out.length > MAX_SKELETON_LEN ? out.substring(0, MAX_SKELETON_LEN) : out;
  }

  static inspect(html: string, meta: StructureInspectMeta): M02StructureReport {
    const titleMatch: RegExpExecArray | null = TITLE_TAG_REGEX.exec(html);
    const pageTitlePresent: boolean = titleMatch !== null && titleMatch[1].trim().length > 0;

    // 1. Collect masked route templates (separating non-board routes so /boards/* never crowds them out)
    const routeSet: Set<string> = new Set<string>();
    const nonBoardRouteSet: Set<string> = new Set<string>();
    const templateToSample: Map<string, string> = new Map<string, string>();
    ATTR_URL_REGEX.lastIndex = 0;
    let urlMatch: RegExpExecArray | null = ATTR_URL_REGEX.exec(html);
    while (urlMatch !== null) {
      const rawUrl: string = urlMatch[1];
      const tpl: string = HtmlStructureInspector.maskRouteTemplate(rawUrl);
      if (tpl.length > 0 && !tpl.startsWith('/static/') && !tpl.endsWith('.css') &&
        !tpl.endsWith('.js') && !tpl.endsWith('.ico') && !tpl.endsWith('.png')) {
        routeSet.add(tpl);
        if (!tpl.startsWith('/boards/')) {
          nonBoardRouteSet.add(tpl);
        }
        if (!templateToSample.has(tpl)) {
          const sample: string = HtmlStructureInspector.sanitizeSamplePath(rawUrl);
          if (sample.length > 0 && !isIgnoredSamplePath(sample)) {
            templateToSample.set(tpl, sample);
          }
        }
      }
      urlMatch = ATTR_URL_REGEX.exec(html);
    }

    const sampleInternalPaths: string[] = buildPrioritizedSamplePaths(templateToSample);

    // 2. Collect script src paths
    const scriptSet: Set<string> = new Set<string>();
    SCRIPT_SRC_REGEX.lastIndex = 0;
    let srcMatch: RegExpExecArray | null = SCRIPT_SRC_REGEX.exec(html);
    while (srcMatch !== null) {
      const masked: string = HtmlStructureInspector.maskRouteTemplate(srcMatch[1]);
      if (masked.length > 0) {
        scriptSet.add(masked);
      }
      srcMatch = SCRIPT_SRC_REGEX.exec(html);
    }

    // 3. Scan inline script blocks for API / v2 / php route pattern hints
    const apiSet: Set<string> = new Set<string>();
    SCRIPT_BLOCK_REGEX.lastIndex = 0;
    let blockMatch: RegExpExecArray | null = SCRIPT_BLOCK_REGEX.exec(html);
    while (blockMatch !== null) {
      const code: string = blockMatch[1];
      API_HINT_REGEX.lastIndex = 0;
      let hintMatch: RegExpExecArray | null = API_HINT_REGEX.exec(code);
      while (hintMatch !== null) {
        const maskedHint: string = HtmlStructureInspector.maskRouteTemplate(hintMatch[1]);
        if (maskedHint.length > 0) {
          apiSet.add(maskedHint);
        }
        hintMatch = API_HINT_REGEX.exec(code);
      }
      blockMatch = SCRIPT_BLOCK_REGEX.exec(html);
    }

    // 4. Collect landmark containers & targeted redacted tag-only skeletons (no raw text)
    const landmarkSet: Set<string> = new Set<string>();
    const prioritySkeletons: string[] = [];
    const fallbackSkeletons: string[] = [];
    TAG_WITH_ATTR_REGEX.lastIndex = 0;
    let tagMatch: RegExpExecArray | null = TAG_WITH_ATTR_REGEX.exec(html);
    while (tagMatch !== null) {
      const tagName: string = tagMatch[1].toLowerCase();
      const attrs: string = tagMatch[2];
      if (tagName === 'script' || tagName === 'style' || tagName === 'meta' || tagName === 'link') {
        tagMatch = TAG_WITH_ATTR_REGEX.exec(html);
        continue;
      }
      const idMatch: RegExpExecArray | null = ID_ATTR_REGEX.exec(attrs);
      const clsMatch: RegExpExecArray | null = CLASS_ATTR_REGEX.exec(attrs);
      const idVal: string = idMatch !== null ? idMatch[1].trim() : '';
      const clsVal: string = clsMatch !== null ? clsMatch[1].trim().replace(/\s+/g, '.') : '';
      const combinedAttr: string = `${idVal} ${clsVal}`;
      if ((idVal.length > 0 && hasLandmarkKeyword(idVal)) || (clsVal.length > 0 && hasLandmarkKeyword(clsVal))) {
        const descriptor: string =
          `${tagName}${idVal.length > 0 ? `#${idVal}` : ''}${clsVal.length > 0 ? `.${clsVal.substring(0, 48)}` : ''}`;
        landmarkSet.add(descriptor);
        const isBlockTag: boolean = tagName === 'section' || tagName === 'div' || tagName === 'ul' ||
          tagName === 'ol' || tagName === 'main' || tagName === 'article' || tagName === 'table';
        if (isBlockTag && !containsAnyToken(combinedAttr, SKIP_SKELETON_TOKENS)) {
          const checkEnd: number = Math.min(html.length, tagMatch.index + 900);
          const checkWindow: string = html.substring(tagMatch.index, checkEnd);
          const isPriority: boolean = containsAnyToken(combinedAttr, PRIORITY_SKELETON_TOKENS) ||
            checkWindow.includes('topic-link') || checkWindow.includes('post-link');
          if (isPriority && prioritySkeletons.length < MAX_SKELETONS) {
            const fragEnd: number = Math.min(html.length, tagMatch.index + 1200);
            const skeleton: string = HtmlStructureInspector.buildRedactedSkeleton(html.substring(tagMatch.index, fragEnd));
            if (skeleton.length > 0) {
              prioritySkeletons.push(skeleton);
            }
          } else if (!isPriority && fallbackSkeletons.length < 3) {
            const fragEnd: number = Math.min(html.length, tagMatch.index + 1200);
            const skeleton: string = HtmlStructureInspector.buildRedactedSkeleton(html.substring(tagMatch.index, fragEnd));
            if (skeleton.length > 0) {
              fallbackSkeletons.push(skeleton);
            }
          }
        }
      }
      tagMatch = TAG_WITH_ATTR_REGEX.exec(html);
    }
    const skeletonLines: string[] = prioritySkeletons.slice(0, MAX_SKELETONS);
    for (let i = 0; i < fallbackSkeletons.length && skeletonLines.length < MAX_SKELETONS; i++) {
      skeletonLines.push(fallbackSkeletons[i]);
    }

    // 5. Detect Nuxt SSR payload & extract redacted object key names ONLY (zero values/PII)
    const nuxtMatch: RegExpExecArray | null = NUXT_DATA_REGEX.exec(html);
    const hasWindowNuxt: boolean = WINDOW_NUXT_REGEX.test(html);
    const hasNuxtData: boolean = nuxtMatch !== null || hasWindowNuxt;
    let nuxtDataByteLength: number = 0;
    const nuxtKeySet: Set<string> = new Set<string>();
    if (nuxtMatch !== null) {
      const payload: string = nuxtMatch[1];
      nuxtDataByteLength = payload.length;
      JSON_KEY_REGEX.lastIndex = 0;
      let keyMatch: RegExpExecArray | null = JSON_KEY_REGEX.exec(payload);
      while (keyMatch !== null && nuxtKeySet.size < MAX_NUXT_KEYS * 2) {
        const keyName: string = keyMatch[1];
        if (!isSensitiveQueryKey(keyName)) {
          nuxtKeySet.add(keyName);
        }
        keyMatch = JSON_KEY_REGEX.exec(payload);
      }
    }
    const lowerFinal: string = meta.finalUrl.toLowerCase();
    const isLoginRedirect: boolean = lowerFinal.includes('/login') || html.toLowerCase().includes('class="login-page');

    return {
      requestedUrl: sanitizeUrlForLog(meta.requestedUrl),
      finalSanitizedUrl: sanitizeUrlForLog(meta.finalUrl),
      statusCode: meta.statusCode,
      contentType: meta.contentType,
      bodyByteLength: meta.bodyByteLength,
      pageTitlePresent: pageTitlePresent,
      uniqueRouteTemplates: pushSortedUnique(routeSet, MAX_ROUTES),
      nonBoardRouteTemplates: pushSortedUnique(nonBoardRouteSet, MAX_NON_BOARD_ROUTES),
      sampleInternalPaths: sampleInternalPaths,
      scriptSrcs: pushSortedUnique(scriptSet, MAX_SCRIPTS),
      apiPatternHints: pushSortedUnique(apiSet, MAX_API_HINTS),
      landmarkContainers: pushSortedUnique(landmarkSet, MAX_LANDMARKS),
      skeletonLines: skeletonLines,
      isLoginRedirect: isLoginRedirect,
      hasNuxtData: hasNuxtData,
      nuxtDataByteLength: nuxtDataByteLength,
      nuxtTopKeys: pushSortedUnique(nuxtKeySet, MAX_NUXT_KEYS)
    };
  }
}
