import { SafeLogger, ServerFavoriteBoard } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const FAV_BLOCK_SPLIT_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bfavorite-block\b[^"']*["'][^>]*>/i;
const BOARD_LINK_REGEX: RegExp = /href\s*=\s*["']\/boards\/([^"'?#\/]+)["']/i;
const NAME_SPAN_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\bname\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;
const UPDATE_LINK_REGEX: RegExp = /<a\b[^>]*class\s*=\s*["'][^"']*\bupdate\b[^"']*["'][^>]*href\s*=\s*["'](\/(?:topics|posts)\/\d+[^"']*)["'][^>]*>([\s\S]*?)<\/a>/i;

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function safeDecode(raw: string): string {
  try {
    return decodeURIComponent(raw);
  } catch (_err) {
    return raw;
  }
}

function isSlugOnly(name: string, slug: string): boolean {
  const n: string = name.trim();
  return n.length === 0 || n.toLowerCase() === slug.trim().toLowerCase();
}

function pickName(a: string, b: string, slug: string): string {
  if (!isSlugOnly(a, slug)) {
    return a.trim();
  }
  if (!isSlugOnly(b, slug)) {
    return b.trim();
  }
  return firstNonEmpty(a.trim(), firstNonEmpty(b.trim(), slug));
}

function extractLastPostPath(lp: NuxtValue): string {
  const topicId: string = (lp.get('topicId')?.asString() ?? '').trim();
  const postId: string = (lp.get('postId')?.asString() ?? '').trim();
  if (topicId.length > 0 && topicId !== '0') {
    return `/topics/${topicId}`;
  }
  if (postId.length > 0 && postId !== '0') {
    return `/posts/${postId}`;
  }
  return '';
}

function parseFromSsr(html: string): ServerFavoriteBoard[] {
  const startIdx: number = html.indexOf('id="favorites-list"');
  const slice: string = startIdx >= 0 ? html.substring(startIdx) : html;
  const chunks: string[] = slice.split(FAV_BLOCK_SPLIT_REGEX);
  if (chunks.length <= 1) {
    return [];
  }
  const out: ServerFavoriteBoard[] = [];
  const seen: Set<string> = new Set<string>();
  for (let i = 1; i < chunks.length; i++) {
    const rawBlock: string = chunks[i];
    const cutoff: number = rawBlock.indexOf('</main>') >= 0
      ? rawBlock.indexOf('</main>')
      : (rawBlock.indexOf('<script') >= 0 ? rawBlock.indexOf('<script') : Math.min(rawBlock.length, 2000));
    const block: string = rawBlock.substring(0, cutoff);
    const linkM: RegExpExecArray | null = BOARD_LINK_REGEX.exec(block);
    if (linkM === null) {
      continue;
    }
    const slug: string = safeDecode(linkM[1].trim());
    const key: string = slug.toLowerCase();
    if (slug.length === 0 || key === 'new' || seen.has(key)) {
      continue;
    }
    seen.add(key);
    const nameM: RegExpExecArray | null = NAME_SPAN_REGEX.exec(block);
    const name: string = nameM !== null ? HtmlEntityUtil.stripHtmlTags(nameM[1]).trim() : slug;
    const unread: boolean = block.includes('red dot') || block.includes('unread');
    const updM: RegExpExecArray | null = UPDATE_LINK_REGEX.exec(block);
    const lastPostPath: string = updM !== null ? updM[1].trim() : '';
    const lastPostTitle: string = updM !== null ? HtmlEntityUtil.stripHtmlTags(updM[2]).trim() : '';
    out.push({
      slug: slug,
      name: pickName(name, '', slug),
      description: '',
      todayCount: 0,
      readOnly: false,
      unread: unread,
      lastPostTitle: lastPostTitle,
      lastPostPath: lastPostPath,
      lastPostAuthor: '',
      lastPostAt: ''
    });
  }
  return out;
}

function parseFromNuxt(root: NuxtValue): ServerFavoriteBoard[] {
  // BFS looking for arrays of board objects carrying slug/engName + favorite/lastPost
  const out: ServerFavoriteBoard[] = [];
  const seen: Set<string> = new Set<string>();
  const queue: NuxtValue[] = [root];
  const visited: Set<NuxtValue> = new Set<NuxtValue>();
  let steps: number = 0;

  while (queue.length > 0 && steps < 2500) {
    const cur: NuxtValue | undefined = queue.shift();
    if (cur === undefined || visited.has(cur)) {
      continue;
    }
    visited.add(cur);
    steps++;

    if (cur.kind === 'array') {
      const arr: NuxtValue[] = cur.asArray();
      if (arr.length > 0 && arr[0].kind === 'object') {
        const first: NuxtValue = arr[0];
        const hasSlug: boolean = first.get('slug') !== null || first.get('engName') !== null;
        const hasBoardTraits: boolean = first.get('lastPost') !== null || first.get('favorite') !== null ||
          first.get('articleCount') !== null || first.get('today') !== null;
        if (hasSlug && hasBoardTraits) {
          for (let i = 0; i < arr.length; i++) {
            const b: NuxtValue = arr[i];
            if (b.kind !== 'object') {
              continue;
            }
            const slug: string = firstNonEmpty(
              (b.get('slug')?.asString() ?? '').trim(),
              (b.get('engName')?.asString() ?? '').trim()
            );
            const key: string = slug.toLowerCase();
            if (slug.length === 0 || key === 'new' || seen.has(key)) {
              continue;
            }
            seen.add(key);
            const name: string = HtmlEntityUtil.decodeHtmlEntities(
              firstNonEmpty((b.get('name')?.asString() ?? '').trim(), slug)
            );
            const description: string = HtmlEntityUtil.decodeHtmlEntities(
              (b.get('description')?.asString() ?? '').trim()
            );
            const todayCount: number = Math.max(0, Math.floor(b.get('today')?.asNumber(0) ?? 0));
            const readOnly: boolean = b.get('readOnly')?.asBoolean(false) ?? false;
            const lpNode: NuxtValue | null = b.get('lastPost');
            let lastPostTitle: string = '';
            let lastPostPath: string = '';
            let lastPostAuthor: string = '';
            let lastPostAt: string = '';
            let unread: boolean = b.get('unread')?.asBoolean(false) ?? false;
            if (lpNode !== null && lpNode.kind === 'object') {
              lastPostTitle = HtmlEntityUtil.decodeHtmlEntities((lpNode.get('title')?.asString() ?? '').trim());
              lastPostPath = extractLastPostPath(lpNode);
              const authorNode: NuxtValue | null = lpNode.get('author');
              if (authorNode !== null && authorNode.kind === 'object') {
                lastPostAuthor = HtmlEntityUtil.decodeHtmlEntities(
                  firstNonEmpty(authorNode.get('nickname')?.asString() ?? '', authorNode.get('name')?.asString() ?? '')
                ).trim();
              } else {
                lastPostAuthor = HtmlEntityUtil.decodeHtmlEntities((authorNode?.asString() ?? '').trim());
              }
              lastPostAt = HtmlEntityUtil.formatCompactTime(lpNode.get('at')?.asString() ?? '');
              if (lpNode.get('unread')?.asBoolean(false) === true) {
                unread = true;
              }
            }
            out.push({
              slug: slug,
              name: pickName(name, '', slug),
              description: description,
              todayCount: todayCount,
              readOnly: readOnly,
              unread: unread,
              lastPostTitle: lastPostTitle,
              lastPostPath: lastPostPath,
              lastPostAuthor: lastPostAuthor,
              lastPostAt: lastPostAt
            });
          }
          if (out.length > 0) {
            return out;
          }
        }
      }
      for (let i = 0; i < arr.length && i < 80; i++) {
        const item: NuxtValue = arr[i];
        if (item.kind === 'object' || item.kind === 'array') {
          queue.push(item);
        }
      }
    } else if (cur.kind === 'object') {
      const keys: string[] = cur.keys();
      for (let i = 0; i < keys.length; i++) {
        const val: NuxtValue | null = cur.get(keys[i]);
        if (val !== null && (val.kind === 'object' || val.kind === 'array')) {
          queue.push(val);
        }
      }
    }
  }
  return out;
}

export class ServerFavoritesParser {
  static parse(html: string): ServerFavoriteBoard[] {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const ssrList: ServerFavoriteBoard[] = parseFromSsr(html);
    const nuxtList: ServerFavoriteBoard[] = parseFromNuxt(nuxtRoot);

    const mergedMap: Map<string, ServerFavoriteBoard> = new Map<string, ServerFavoriteBoard>();
    const order: string[] = [];

    const addItem = (item: ServerFavoriteBoard): void => {
      const key: string = item.slug.toLowerCase();
      const existing: ServerFavoriteBoard | undefined = mergedMap.get(key);
      if (existing === undefined) {
        mergedMap.set(key, item);
        order.push(key);
      } else {
        mergedMap.set(key, {
          slug: existing.slug,
          name: pickName(existing.name, item.name, existing.slug),
          description: firstNonEmpty(item.description, existing.description),
          todayCount: item.todayCount > 0 ? item.todayCount : existing.todayCount,
          readOnly: item.readOnly || existing.readOnly,
          unread: item.unread || existing.unread,
          lastPostTitle: firstNonEmpty(item.lastPostTitle, existing.lastPostTitle),
          lastPostPath: firstNonEmpty(item.lastPostPath, existing.lastPostPath),
          lastPostAuthor: firstNonEmpty(item.lastPostAuthor, existing.lastPostAuthor),
          lastPostAt: firstNonEmpty(item.lastPostAt, existing.lastPostAt)
        });
      }
    };

    for (let i = 0; i < ssrList.length; i++) {
      addItem(ssrList[i]);
    }
    for (let i = 0; i < nuxtList.length; i++) {
      addItem(nuxtList[i]);
    }

    const result: ServerFavoriteBoard[] = [];
    let unreadCount: number = 0;
    for (let i = 0; i < order.length; i++) {
      const rec: ServerFavoriteBoard | undefined = mergedMap.get(order[i]);
      if (rec !== undefined) {
        if (rec.unread) {
          unreadCount++;
        }
        result.push(rec);
      }
    }

    SafeLogger.info(`[DATA] ServerFavorites parsed: count=${result.length} unread=${unreadCount}`);
    return result;
  }
}
