import { sanitizeUrlForLog } from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '../security/HostAllowlist';
import { HtmlStructureInspector } from './HtmlStructureInspector';

export interface M20HtmlContractReport {
  pageLabel: string;
  metaTokenNames: string[];
  forms: string[];
  p1Routes: string[];
  entryChunks: string[];
  nuxtChunks: string[];
  nuxtKeys: string[];
  nuxtSections: string[];
  skeletons: string[];
  firstTopicSamplePath: string;
  firstMailSamplePath: string;
  firstReplySamplePath: string;
  firstNewTopicSamplePath: string;
}

export interface M20JsContractReport {
  bundlePath: string;
  apiEndpoints: string[];
  writeClues: string[];
}

const MAX_P1_ROUTES: number = 40;
const MAX_CHUNKS: number = 48;
const MAX_NUXT_KEYS: number = 120;
const MAX_NUXT_SECTIONS: number = 20;
const MAX_SKELETONS: number = 4;
const MAX_FORMS: number = 12;
const MAX_JS_ENDPOINTS: number = 100;
const MAX_JS_CLUES: number = 60;
const MAX_CLUE_LEN: number = 120;

const NUXT_DATA_REGEX: RegExp = /<script\b[^>]*\bid\s*=\s*["']__NUXT_DATA__["'][^>]*>([\s\S]*?)<\/script>/i;
const META_TAG_REGEX: RegExp = /<meta\b([^>]*)>/gi;
const ATTR_NAME_REGEX: RegExp = /\bname\s*=\s*["']([^"']+)["']/i;
const ATTR_METHOD_REGEX: RegExp = /\bmethod\s*=\s*["']([^"']+)["']/i;
const ATTR_ACTION_REGEX: RegExp = /\baction\s*=\s*["']([^"']+)["']/i;
const ATTR_HREF_REGEX: RegExp = /\bhref\s*=\s*["']([^"']+)["']/gi;
const ATTR_SRC_REGEX: RegExp = /\bsrc\s*=\s*["']([^"']+)["']/gi;
const FORM_BLOCK_REGEX: RegExp = /<form\b([^>]*)>([\s\S]*?)<\/form>/gi;
const FIELD_TAG_REGEX: RegExp = /<(?:input|textarea|select)\b([^>]*)>/gi;
const JSON_KEY_REGEX: RegExp = /"([A-Za-z_][A-Za-z0-9_]{1,36})"\s*:/g;
const JSON_KEY_VAL_TYPE_REGEX: RegExp = /"([A-Za-z_][A-Za-z0-9_]{1,36})"\s*:\s*([\["{0-9tfn\-])/g;
const TOPIC_SAMPLE_REGEX: RegExp = /href\s*=\s*["'](\/topics\/\d+)["']/i;
const REPLY_SAMPLE_REGEX: RegExp = /href\s*=\s*["'](\/posts\/\d+\/reply)["']/i;
const NEW_TOPIC_SAMPLE_REGEX: RegExp = /href\s*=\s*["'](\/boards\/[^"'?#\/]+\/new)["']/i;
const JS_API_REGEX: RegExp = /["'`](\/(?:api|v2|_api|ajax|boards|topics|posts|favorites|notifications|media|uploads|attachments)[A-Za-z0-9_.\-/:${}?=&]*)["'`]/g;

const P1_ROUTE_TOKENS: string[] = [
  'mail', 'message', 'notice', 'notif', 'alert', 'fav', 'post', 'new',
  'reply', 'edit', 'user', 'profile', 'account', 'mention', 'inbox', 'draft', 'upload'
];

const MAIL_SAMPLE_TOKENS: string[] = [
  '/mail', '/messages', '/message', '/notifications', '/notification', '/notices', '/inbox'
];

const SENSITIVE_KEY_TOKENS: string[] = [
  'password', 'pwd', 'secret', 'session', 'phpsessid', 'skey', 'cookie', 'ticket'
];

const SECTION_KEY_TOKENS: string[] = [
  'user', 'me', 'csrf', 'capabilities', 'features', 'marks', 'onlinestatus',
  'favorites', 'favorite', 'mail', 'notice', 'notification', 'unread',
  'board', 'topic', 'post', 'reply', 'upload', 'attachment'
];

const SKELETON_MARKERS: string[] = [
  'id="favorites-list"',
  'class="favorite-block',
  'id="icon-mail"',
  'class="mail',
  'class="notice',
  'class="reply',
  'class="editor',
  'class="compose',
  '<form'
];

const JS_WRITE_CLUE_TOKENS: string[] = [
  '$fetch(',
  'useFetch(',
  'method:"POST"',
  "method:'POST'",
  'method:"PUT"',
  'method:"DELETE"',
  'method:"PATCH"',
  'x-csrf',
  'X-CSRF',
  'csrf',
  'FormData',
  '/reply',
  '/new',
  'favorite',
  'reaction',
  'upload',
  'attachment',
  'markRead'
];

function sortedUnique(set: Set<string>, limit: number): string[] {
  const arr: string[] = [];
  set.forEach((v: string) => {
    arr.push(v);
  });
  arr.sort();
  return arr.length > limit ? arr.slice(0, limit) : arr;
}

function hasAnyToken(value: string, tokens: string[]): boolean {
  const lower: string = value.toLowerCase();
  for (let i = 0; i < tokens.length; i++) {
    if (lower.includes(tokens[i])) {
      return true;
    }
  }
  return false;
}

function isSensitiveKeyName(name: string): boolean {
  return hasAnyToken(name, SENSITIVE_KEY_TOKENS);
}

function classifyJsonTypeChar(ch: string): string {
  if (ch === '{') {
    return 'obj';
  }
  if (ch === '[') {
    return 'arr';
  }
  if (ch === '"') {
    return 'str';
  }
  if (ch === 't' || ch === 'f') {
    return 'bool';
  }
  if (ch === 'n') {
    return 'null';
  }
  return 'num';
}

function collapseSnippet(raw: string): string {
  const collapsed: string = raw.replace(/\s+/g, ' ').trim();
  if (collapsed.length > MAX_CLUE_LEN) {
    return collapsed.substring(0, MAX_CLUE_LEN);
  }
  return collapsed;
}

function extractNuxtChunkPath(rawUrl: string): string {
  const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, rawUrl);
  if (resolved === null) {
    return '';
  }
  let rel: string = resolved;
  if (rel.startsWith(PKU_BBS_ORIGIN)) {
    rel = rel.substring(PKU_BBS_ORIGIN.length);
  }
  const qIdx: number = rel.indexOf('?');
  const pathOnly: string = qIdx >= 0 ? rel.substring(0, qIdx) : rel;
  if (pathOnly.startsWith('/_nuxt/') && pathOnly.endsWith('.js')) {
    return pathOnly;
  }
  return '';
}

/**
 * Strictly read-only, privacy-safe contract inspector for Phase 2 M2.0.
 * Never returns cookie values, CSRF token values, usernames, or private post/mail text.
 */
export class M20ContractInspector {
  static inspectHtmlContracts(html: string, pageLabel: string): M20HtmlContractReport {
    // 1. Meta token NAMES only (never content values)
    const metaSet: Set<string> = new Set<string>();
    META_TAG_REGEX.lastIndex = 0;
    let mMeta: RegExpExecArray | null = META_TAG_REGEX.exec(html);
    while (mMeta !== null) {
      const nameM: RegExpExecArray | null = ATTR_NAME_REGEX.exec(mMeta[1]);
      if (nameM !== null) {
        const mName: string = nameM[1].trim();
        const lowerName: string = mName.toLowerCase();
        if (lowerName.includes('csrf') || lowerName.includes('xsrf') || lowerName.includes('token')) {
          metaSet.add(mName);
        }
      }
      mMeta = META_TAG_REGEX.exec(html);
    }

    // 2. Forms: method + masked action + child field NAMES only
    const forms: string[] = [];
    FORM_BLOCK_REGEX.lastIndex = 0;
    let mForm: RegExpExecArray | null = FORM_BLOCK_REGEX.exec(html);
    while (mForm !== null && forms.length < MAX_FORMS) {
      const formAttrs: string = mForm[1];
      const formBody: string = mForm[2];
      const methodM: RegExpExecArray | null = ATTR_METHOD_REGEX.exec(formAttrs);
      const actionM: RegExpExecArray | null = ATTR_ACTION_REGEX.exec(formAttrs);
      const method: string = methodM !== null ? methodM[1].trim().toUpperCase() : 'GET';
      const action: string = actionM !== null
        ? HtmlStructureInspector.maskRouteTemplate(actionM[1].trim())
        : '';
      const fieldSet: Set<string> = new Set<string>();
      FIELD_TAG_REGEX.lastIndex = 0;
      let mField: RegExpExecArray | null = FIELD_TAG_REGEX.exec(formBody);
      while (mField !== null) {
        const fnM: RegExpExecArray | null = ATTR_NAME_REGEX.exec(mField[1]);
        if (fnM !== null && fnM[1].trim().length > 0) {
          fieldSet.add(fnM[1].trim());
        }
        mField = FIELD_TAG_REGEX.exec(formBody);
      }
      const fields: string = sortedUnique(fieldSet, 20).join(',');
      forms.push(`${method} ${action || '<self>'} fields=[${fields}]`);
      mForm = FORM_BLOCK_REGEX.exec(html);
    }

    // 3. Masked P1 href templates + /_nuxt/*.js chunks + first mail/reply/new sample paths
    const p1RouteSet: Set<string> = new Set<string>();
    const entryChunkSet: Set<string> = new Set<string>();
    const chunkSet: Set<string> = new Set<string>();
    let firstMailSamplePath: string = '';

    ATTR_HREF_REGEX.lastIndex = 0;
    let mHref: RegExpExecArray | null = ATTR_HREF_REGEX.exec(html);
    while (mHref !== null) {
      const rawHref: string = mHref[1];
      const chunkPath: string = extractNuxtChunkPath(rawHref);
      if (chunkPath.length > 0) {
        chunkSet.add(chunkPath);
      } else {
        const masked: string = HtmlStructureInspector.maskRouteTemplate(rawHref);
        if (masked.length > 0 && hasAnyToken(masked, P1_ROUTE_TOKENS)) {
          p1RouteSet.add(masked);
        }
        if (firstMailSamplePath.length === 0) {
          const sample: string = HtmlStructureInspector.sanitizeSamplePath(rawHref);
          const lowerSample: string = sample.toLowerCase();
          if (sample.length > 0 && hasAnyToken(lowerSample, MAIL_SAMPLE_TOKENS)) {
            firstMailSamplePath = sample;
          }
        }
      }
      mHref = ATTR_HREF_REGEX.exec(html);
    }

    ATTR_SRC_REGEX.lastIndex = 0;
    let mSrc: RegExpExecArray | null = ATTR_SRC_REGEX.exec(html);
    while (mSrc !== null) {
      const chunkPath: string = extractNuxtChunkPath(mSrc[1]);
      if (chunkPath.length > 0) {
        entryChunkSet.add(chunkPath);
        chunkSet.add(chunkPath);
      }
      mSrc = ATTR_SRC_REGEX.exec(html);
    }

    // 4. First topic, reply, and new-topic sample paths for polite read-only inspection
    let firstTopicSamplePath: string = '';
    const topicM: RegExpExecArray | null = TOPIC_SAMPLE_REGEX.exec(html);
    if (topicM !== null) {
      firstTopicSamplePath = HtmlStructureInspector.sanitizeSamplePath(topicM[1]);
    }
    let firstReplySamplePath: string = '';
    const replyM: RegExpExecArray | null = REPLY_SAMPLE_REGEX.exec(html);
    if (replyM !== null) {
      firstReplySamplePath = HtmlStructureInspector.sanitizeSamplePath(replyM[1]);
    }
    let firstNewTopicSamplePath: string = '';
    const newTopicM: RegExpExecArray | null = NEW_TOPIC_SAMPLE_REGEX.exec(html);
    if (newTopicM !== null) {
      firstNewTopicSamplePath = HtmlStructureInspector.sanitizeSamplePath(newTopicM[1]);
    }

    // 5. Redacted __NUXT_DATA__ keys & section type tags ONLY (never values!)
    const nuxtKeySet: Set<string> = new Set<string>();
    const sectionSet: Set<string> = new Set<string>();
    const nuxtM: RegExpExecArray | null = NUXT_DATA_REGEX.exec(html);
    if (nuxtM !== null) {
      const payload: string = nuxtM[1];
      JSON_KEY_REGEX.lastIndex = 0;
      let kM: RegExpExecArray | null = JSON_KEY_REGEX.exec(payload);
      while (kM !== null && nuxtKeySet.size < MAX_NUXT_KEYS * 2) {
        const keyName: string = kM[1];
        if (!isSensitiveKeyName(keyName)) {
          nuxtKeySet.add(keyName);
        }
        kM = JSON_KEY_REGEX.exec(payload);
      }

      JSON_KEY_VAL_TYPE_REGEX.lastIndex = 0;
      let ktM: RegExpExecArray | null = JSON_KEY_VAL_TYPE_REGEX.exec(payload);
      while (ktM !== null && sectionSet.size < MAX_NUXT_SECTIONS) {
        const keyName: string = ktM[1];
        const lowerKey: string = keyName.toLowerCase();
        if (!isSensitiveKeyName(keyName) && hasAnyToken(lowerKey, SECTION_KEY_TOKENS)) {
          const typeTag: string = classifyJsonTypeChar(ktM[2]);
          const tailStart: number = Math.min(payload.length, ktM.index);
          const tailEnd: number = Math.min(payload.length, ktM.index + 280);
          const windowSlice: string = payload.substring(tailStart, tailEnd);
          const nearbySet: Set<string> = new Set<string>();
          JSON_KEY_REGEX.lastIndex = 0;
          let nearM: RegExpExecArray | null = JSON_KEY_REGEX.exec(windowSlice);
          while (nearM !== null && nearbySet.size < 8) {
            const nk: string = nearM[1];
            if (nk !== keyName && !isSensitiveKeyName(nk)) {
              nearbySet.add(nk);
            }
            nearM = JSON_KEY_REGEX.exec(windowSlice);
          }
          const nearList: string = sortedUnique(nearbySet, 8).join(',');
          sectionSet.add(`${keyName}:${typeTag} near=[${nearList}]`);
        }
        ktM = JSON_KEY_VAL_TYPE_REGEX.exec(payload);
      }
    }

    // 6. Redacted tag-only skeletons around P1 DOM markers
    const skeletons: string[] = [];
    const lowerHtml: string = html.toLowerCase();
    for (let i = 0; i < SKELETON_MARKERS.length && skeletons.length < MAX_SKELETONS; i++) {
      const marker: string = SKELETON_MARKERS[i];
      const idx: number = lowerHtml.indexOf(marker.toLowerCase());
      if (idx < 0) {
        continue;
      }
      const openIdx: number = html.lastIndexOf('<', idx);
      const start: number = openIdx >= 0 ? openIdx : idx;
      const end: number = Math.min(html.length, start + 1200);
      const skel: string = HtmlStructureInspector.buildRedactedSkeleton(html.substring(start, end));
      if (skel.length > 0) {
        skeletons.push(`${marker} => ${skel}`);
      }
    }

    return {
      pageLabel: pageLabel,
      metaTokenNames: sortedUnique(metaSet, 12),
      forms: forms,
      p1Routes: sortedUnique(p1RouteSet, MAX_P1_ROUTES),
      entryChunks: sortedUnique(entryChunkSet, 12),
      nuxtChunks: sortedUnique(chunkSet, MAX_CHUNKS),
      nuxtKeys: sortedUnique(nuxtKeySet, MAX_NUXT_KEYS),
      nuxtSections: sortedUnique(sectionSet, MAX_NUXT_SECTIONS),
      skeletons: skeletons,
      firstTopicSamplePath: firstTopicSamplePath,
      firstMailSamplePath: firstMailSamplePath,
      firstReplySamplePath: firstReplySamplePath,
      firstNewTopicSamplePath: firstNewTopicSamplePath
    };
  }

  static inspectJsBundleContracts(jsText: string, bundlePath: string): M20JsContractReport {
    const endpointSet: Set<string> = new Set<string>();
    JS_API_REGEX.lastIndex = 0;
    let mApi: RegExpExecArray | null = JS_API_REGEX.exec(jsText);
    while (mApi !== null && endpointSet.size < MAX_JS_ENDPOINTS * 2) {
      const ep: string = mApi[1].trim();
      if (ep.length > 3 && ep.length <= 120) {
        endpointSet.add(ep);
      }
      mApi = JS_API_REGEX.exec(jsText);
    }

    const clueSet: Set<string> = new Set<string>();
    for (let i = 0; i < JS_WRITE_CLUE_TOKENS.length && clueSet.size < MAX_JS_CLUES; i++) {
      const token: string = JS_WRITE_CLUE_TOKENS[i];
      let fromIdx: number = 0;
      let hitsForToken: number = 0;
      while (hitsForToken < 4 && clueSet.size < MAX_JS_CLUES) {
        const idx: number = jsText.indexOf(token, fromIdx);
        if (idx < 0) {
          break;
        }
        const start: number = Math.max(0, idx - 35);
        const end: number = Math.min(jsText.length, idx + token.length + 55);
        const snippet: string = collapseSnippet(jsText.substring(start, end));
        if (snippet.length > 0) {
          clueSet.add(`[${token}] ${snippet}`);
        }
        hitsForToken++;
        fromIdx = idx + token.length;
      }
    }

    return {
      bundlePath: sanitizeUrlForLog(bundlePath),
      apiEndpoints: sortedUnique(endpointSet, MAX_JS_ENDPOINTS),
      writeClues: sortedUnique(clueSet, MAX_JS_CLUES)
    };
  }
}
