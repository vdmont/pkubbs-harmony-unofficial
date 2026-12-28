import {
  NotificationFilterOption,
  NotificationItem,
  NotificationsPage,
  SafeLogger
} from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const LIST_FILTER_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\blist-filter\b[^"']*["'][^>]*>([\s\S]*?)<\/div>\s*<div\b[^>]*class\s*=\s*["'][^"']*\blist-options\b/i;
const FILTER_ITEM_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["']([^"']*\bfilter-item\b[^"']*)["'][^>]*>([\s\S]*?)<\/div>/gi;
const HREF_REGEX: RegExp = /href\s*=\s*["']([^"']+)["']/i;
const FILTER_QUERY_REGEX: RegExp = /[?&]filter=([^"'&#]+)/i;
const NOTICE_DIGIT_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\bnotice-digit\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;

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

function parseFilterOptions(html: string, currentFilter: string): NotificationFilterOption[] {
  const filters: NotificationFilterOption[] = [];
  const seen: Set<string> = new Set<string>();
  const blockMatch: RegExpExecArray | null = LIST_FILTER_REGEX.exec(html);
  if (blockMatch !== null) {
    const body: string = blockMatch[1];
    FILTER_ITEM_REGEX.lastIndex = 0;
    let m: RegExpExecArray | null = FILTER_ITEM_REGEX.exec(body);
    while (m !== null) {
      const classes: string = m[1];
      const inner: string = m[2];
      const label: string = HtmlEntityUtil.stripHtmlTags(inner).trim();
      const hrefM: RegExpExecArray | null = HREF_REGEX.exec(inner);
      let filterParam: string = '';
      if (hrefM !== null) {
        const qM: RegExpExecArray | null = FILTER_QUERY_REGEX.exec(hrefM[1]);
        if (qM !== null) {
          filterParam = safeDecode(qM[1].trim());
        }
      }
      if (label.length > 0 && !seen.has(filterParam)) {
        seen.add(filterParam);
        filters.push({
          label: label,
          filterParam: filterParam,
          active: currentFilter.length > 0 ? filterParam === currentFilter : classes.includes('active')
        });
      }
      m = FILTER_ITEM_REGEX.exec(body);
    }
  }
  return filters;
}

function extractActorNameAndAvatar(obj: NuxtValue): [string, string] {
  const actorKeys: string[] = ['actor', 'sender', 'from', 'author', 'user'];
  let name: string = '';
  let avatarUrl: string = '';
  for (let i = 0; i < actorKeys.length; i++) {
    const node: NuxtValue | null = obj.get(actorKeys[i]);
    if (node === null || node.isNull()) {
      continue;
    }
    if (node.kind === 'object') {
      if (name.length === 0) {
        name = HtmlEntityUtil.decodeHtmlEntities(
          firstNonEmpty(
            node.get('nickname')?.asString() ?? '',
            firstNonEmpty(node.get('username')?.asString() ?? '', node.get('name')?.asString() ?? '')
          )
        ).trim();
      }
      if (avatarUrl.length === 0) {
        const directAv: string = firstNonEmpty(
          node.get('avatarUrl')?.asString() ?? '',
          node.get('avatar')?.asString() ?? ''
        ).trim();
        if (directAv.length > 0) {
          avatarUrl = directAv;
        } else {
          const avId: number = node.get('avatarId')?.asNumber(0) ?? 0;
          if (avId > 0) {
            avatarUrl = `/media/avatars/${Math.floor(avId)}`;
          }
        }
      }
    } else if (node.kind === 'string' && name.length === 0) {
      name = HtmlEntityUtil.decodeHtmlEntities(node.asString()).trim();
    }
  }
  return [name, avatarUrl];
}

function extractTargetPath(obj: NuxtValue): string {
  const directLink: string = firstNonEmpty(
    (obj.get('link')?.asString() ?? '').trim(),
    (obj.get('url')?.asString() ?? '').trim()
  );
  if (directLink.startsWith('/topics/') || directLink.startsWith('/posts/') || directLink.startsWith('/boards/')) {
    return directLink;
  }
  const topicId: string = (obj.get('topicId')?.asString() ?? '').trim();
  if (topicId.length > 0 && topicId !== '0') {
    return `/topics/${topicId}`;
  }
  const postId: string = (obj.get('postId')?.asString() ?? '').trim();
  if (postId.length > 0 && postId !== '0') {
    return `/posts/${postId}`;
  }
  const target: NuxtValue | null = obj.get('target');
  if (target !== null && target.kind === 'string') {
    const rawTarget: string = target.asString().trim();
    if (rawTarget.startsWith('/topics/') || rawTarget.startsWith('/posts/') || rawTarget.startsWith('/boards/')) {
      return rawTarget;
    }
  } else if (target !== null && target.kind === 'object') {
    const tId: string = (target.get('topicId')?.asString() ?? '').trim();
    if (tId.length > 0 && tId !== '0') {
      return `/topics/${tId}`;
    }
    const pId: string = (target.get('postId')?.asString() ?? '').trim();
    if (pId.length > 0 && pId !== '0') {
      return `/posts/${pId}`;
    }
  }
  return '';
}

export class NotificationsParser {
  static parse(html: string, requestedFilter: string, requestedPage: number): NotificationsPage {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const filters: NotificationFilterOption[] = parseFilterOptions(html, requestedFilter);

    let currentPage: number = requestedPage > 0 ? requestedPage : 1;
    let totalPages: number = currentPage;
    let totalCount: number = 0;
    const pagingNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'paging');
    if (pagingNode !== null && pagingNode.kind === 'object') {
      const p: number = pagingNode.get('page')?.asNumber(currentPage) ?? currentPage;
      const ps: number = pagingNode.get('pages')?.asNumber(0) ?? 0;
      const tot: number = pagingNode.get('total')?.asNumber(0) ?? 0;
      if (p > 0) {
        currentPage = Math.floor(p);
      }
      if (ps > 0) {
        totalPages = Math.floor(ps);
      }
      if (tot > 0) {
        totalCount = Math.floor(tot);
      }
    }

    let unreadCount: number = 0;
    const unreadNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'unread');
    if (unreadNode !== null && unreadNode.kind === 'number') {
      unreadCount = Math.max(0, Math.floor(unreadNode.asNumber(0)));
    } else {
      const dm: RegExpExecArray | null = NOTICE_DIGIT_REGEX.exec(html);
      if (dm !== null) {
        const parsed: number = parseInt(HtmlEntityUtil.stripHtmlTags(dm[1]).trim(), 10);
        if (!isNaN(parsed) && parsed >= 0) {
          unreadCount = parsed;
        }
      }
    }

    const items: NotificationItem[] = [];
    let sampleItemKeys: string[] = [];
    const itemsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'items');
    if (itemsNode !== null && itemsNode.kind === 'array') {
      const arr: NuxtValue[] = itemsNode.asArray();
      if (arr.length > 0 && arr[0].kind === 'object') {
        sampleItemKeys = arr[0].keys().slice(0, 14);
      }
      for (let i = 0; i < arr.length; i++) {
        const obj: NuxtValue = arr[i];
        if (obj.kind !== 'object') {
          continue;
        }
        const id: string = firstNonEmpty((obj.get('id')?.asString() ?? '').trim(), `${currentPage}_${i + 1}`);
        const kind: string = firstNonEmpty(
          (obj.get('kind')?.asString() ?? '').trim(),
          (obj.get('type')?.asString() ?? '').trim()
        );
        const title: string = HtmlEntityUtil.htmlToReadableText(
          firstNonEmpty(obj.get('title')?.asString() ?? '', obj.get('subject')?.asString() ?? '')
        ).trim();
        const excerpt: string = HtmlEntityUtil.htmlToReadableText(
          firstNonEmpty(
            obj.get('excerpt')?.asString() ?? '',
            firstNonEmpty(
              obj.get('content')?.asString() ?? '',
              firstNonEmpty(obj.get('message')?.asString() ?? '', obj.get('summary')?.asString() ?? '')
            )
          )
        ).trim();
        const actor: [string, string] = extractActorNameAndAvatar(obj);
        const targetPath: string = extractTargetPath(obj);
        const createdAt: string = HtmlEntityUtil.formatCompactTime(
          firstNonEmpty(obj.get('createdAt')?.asString() ?? '', obj.get('at')?.asString() ?? '')
        );
        const unreadExplicit: NuxtValue | null = obj.get('unread');
        const readExplicit: NuxtValue | null = obj.get('read');
        const isUnread: boolean = unreadExplicit !== null && unreadExplicit.kind === 'boolean'
          ? unreadExplicit.asBoolean(false)
          : (readExplicit !== null && readExplicit.kind === 'boolean' ? !readExplicit.asBoolean(true) : false);

        if (title.length > 0 || excerpt.length > 0 || targetPath.length > 0) {
          items.push({
            id: id,
            kind: kind,
            title: title,
            excerpt: excerpt,
            actorName: actor[0],
            actorAvatarUrl: actor[1],
            targetPath: targetPath,
            createdAt: createdAt,
            unread: isUnread
          });
        }
      }
    }

    const hasMore: boolean = totalPages > currentPage;
    // Strictly non-PII summary log
    SafeLogger.info(
      `[DATA] Notifications parsed: filter=${requestedFilter || 'all'} items=${items.length} ` +
      `unread=${unreadCount} page=${currentPage}/${totalPages} itemKeys=[${sampleItemKeys.join(',')}]`
    );

    return {
      filter: requestedFilter,
      filters: filters,
      items: items,
      currentPage: currentPage,
      totalPages: totalPages,
      totalCount: totalCount,
      unreadCount: unreadCount,
      hasMore: hasMore,
      fetchedAt: Date.now()
    };
  }
}
