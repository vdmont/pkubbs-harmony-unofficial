import { BoardInfo, BoardThreadListPage, ThreadSummary } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const BOARD_HEAD_NAME_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\bhead-name\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;
const BOARD_ROW_START_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["']([^"']*\bboard-row\b[^"']*)["'][^>]*>/gi;
const ROW_LINK_REGEX: RegExp = /<a\b[^>]*class\s*=\s*["'][^"']*\brow-link\b[^"']*["'][^>]*href\s*=\s*["'](\/(?:topics|posts)\/(\d+)[^"']*)["'][^>]*>/i;
const ROW_TITLE_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\brow-title-text\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;
const ROW_AUTHOR_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\brow-author\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;
const ROW_REPLY_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\brow-reply\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;
const ROW_TIME_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\brow-(?:time|last)\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

interface RowStartMatch {
  index: number;
  end: number;
  classes: string;
}

export class BoardThreadListParser {
  static parse(html: string, boardSlug: string, requestedPage: number): BoardThreadListPage {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const board: BoardInfo = BoardThreadListParser.parseBoardInfo(html, nuxtRoot, boardSlug);
    const nuxtThreads: ThreadSummary[] = BoardThreadListParser.parseNuxtItems(nuxtRoot, board);
    const ssrThreads: ThreadSummary[] = BoardThreadListParser.parseSsrRows(html, board);

    const threads: ThreadSummary[] = BoardThreadListParser.mergeThreads(ssrThreads, nuxtThreads);

    let currentPage: number = requestedPage > 0 ? requestedPage : 1;
    let totalPages: number = currentPage;
    const pagingNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'paging');
    if (pagingNode !== null && pagingNode.kind === 'object') {
      const p: number = pagingNode.get('page')?.asNumber(currentPage) ?? currentPage;
      const ps: number = pagingNode.get('pages')?.asNumber(0) ?? 0;
      if (p > 0) {
        currentPage = p;
      }
      if (ps > 0) {
        totalPages = ps;
      }
    }
    const pageNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'pages');
    if (totalPages === currentPage && pageNode !== null && pageNode.kind === 'number') {
      const ps2: number = pageNode.asNumber(0);
      if (ps2 > 0) {
        totalPages = ps2;
      }
    }
    const hasMore: boolean = totalPages > currentPage ? true : (totalPages === currentPage && pagingNode === null && threads.length >= 15);

    return {
      board: board,
      threads: threads,
      currentPage: currentPage,
      totalPages: totalPages,
      hasMore: hasMore,
      fetchedAt: Date.now()
    };
  }

  private static parseBoardInfo(html: string, root: NuxtValue, boardSlug: string): BoardInfo {
    const headMatch: RegExpExecArray | null = BOARD_HEAD_NAME_REGEX.exec(html);
    const ssrName: string = headMatch !== null ? HtmlEntityUtil.stripHtmlTags(headMatch[1]) : '';
    const boardNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'board');
    if (boardNode !== null && boardNode.kind === 'object') {
      const slug: string = firstNonEmpty(
        boardNode.get('slug')?.asString() ?? '',
        firstNonEmpty(boardNode.get('engName')?.asString() ?? '', boardSlug)
      );
      const name: string = HtmlEntityUtil.decodeHtmlEntities(
        firstNonEmpty(boardNode.get('name')?.asString() ?? '', firstNonEmpty(ssrName, slug))
      );
      const desc: string = HtmlEntityUtil.decodeHtmlEntities(boardNode.get('description')?.asString() ?? '');
      const online: number = boardNode.get('online')?.asNumber(-1) ?? -1;
      const articles: number = boardNode.get('articleCount')?.asNumber(-1) ?? -1;
      const readOnly: boolean = boardNode.get('readOnly')?.asBoolean(false) ?? false;
      const anonymous: boolean = boardNode.get('anonymous')?.asBoolean(false) ?? false;
      return {
        id: firstNonEmpty(boardNode.get('id')?.asString() ?? '', slug),
        slug: slug,
        name: firstNonEmpty(name, slug),
        zoneId: '',
        zoneName: boardNode.get('section')?.asString() ?? '',
        description: desc,
        onlineCount: online >= 0 ? online : undefined,
        articleCount: articles >= 0 ? articles : undefined,
        readOnly: readOnly,
        anonymous: anonymous
      };
    }
    return {
      id: boardSlug,
      slug: boardSlug,
      name: firstNonEmpty(ssrName, boardSlug),
      zoneId: '',
      zoneName: '',
      description: ''
    };
  }

  private static parseNuxtItems(root: NuxtValue, board: BoardInfo): ThreadSummary[] {
    const itemsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'items');
    if (itemsNode === null || itemsNode.kind !== 'array') {
      return [];
    }
    const items: NuxtValue[] = itemsNode.asArray();
    const out: ThreadSummary[] = [];
    for (let i = 0; i < items.length; i++) {
      const item: NuxtValue = items[i];
      if (item.kind !== 'object') {
        continue;
      }
      const title: string = HtmlEntityUtil.decodeHtmlEntities(item.get('title')?.asString() ?? '').trim();
      const topicId: string = item.get('topicId')?.asString() ?? '';
      const postId: string = item.get('postId')?.asString() ?? '';
      const rawId: string = item.get('id')?.asString() ?? '';
      const pinned: boolean = item.get('pinned')?.asBoolean(false) ?? false;
      const hasAttachment: boolean = item.get('hasAttachment')?.asBoolean(false) ?? false;
      const replyCount: number = item.get('replyCount')?.asNumber(0) ?? 0;

      let detailPath: string = '';
      if (pinned && postId.length > 0 && postId !== '0') {
        detailPath = `/posts/${postId}`;
      } else if (topicId.length > 0 && topicId !== '0') {
        detailPath = `/topics/${topicId}`;
      } else if (postId.length > 0 && postId !== '0') {
        detailPath = `/posts/${postId}`;
      } else if (rawId.length > 0 && rawId !== '0') {
        detailPath = pinned ? `/posts/${rawId}` : `/topics/${rawId}`;
      }

      const id: string = firstNonEmpty(topicId !== '0' ? topicId : '', firstNonEmpty(postId !== '0' ? postId : '', rawId));
      const authorObj: NuxtValue | null = item.get('author');
      const authorName: string = authorObj !== null && authorObj.kind === 'object'
        ? firstNonEmpty(authorObj.get('nickname')?.asString() ?? '', authorObj.get('name')?.asString() ?? '')
        : (authorObj?.asString() ?? '');
      const updatedRaw: string = firstNonEmpty(
        item.get('lastAt')?.asString() ?? '',
        item.get('createdAt')?.asString() ?? ''
      );

      if (title.length > 0 && detailPath.length > 0) {
        out.push({
          id: firstNonEmpty(id, `${i + 1}`),
          boardId: board.slug,
          boardName: board.name,
          title: title,
          author: HtmlEntityUtil.decodeHtmlEntities(authorName).trim(),
          replyCount: replyCount >= 0 ? replyCount : 0,
          updatedAt: HtmlEntityUtil.formatCompactTime(updatedRaw),
          pinned: pinned,
          detailPath: detailPath,
          hasAttachment: hasAttachment
        });
      }
    }
    return out;
  }

  private static parseSsrRows(html: string, board: BoardInfo): ThreadSummary[] {
    const startIdx: number = html.indexOf('class="board-rows"');
    const slice: string = startIdx >= 0 ? html.substring(startIdx) : html;
    const matches: RowStartMatch[] = [];
    BOARD_ROW_START_REGEX.lastIndex = 0;
    let m: RegExpExecArray | null = BOARD_ROW_START_REGEX.exec(slice);
    while (m !== null) {
      matches.push({ index: m.index, end: m.index + m[0].length, classes: m[1] });
      m = BOARD_ROW_START_REGEX.exec(slice);
    }
    const out: ThreadSummary[] = [];
    for (let i = 0; i < matches.length; i++) {
      const cur = matches[i];
      const nextIndex: number = i + 1 < matches.length ? matches[i + 1].index : Math.min(slice.length, cur.end + 1800);
      const rowHtml: string = slice.substring(cur.end, nextIndex);
      const linkMatch: RegExpExecArray | null = ROW_LINK_REGEX.exec(rowHtml);
      const titleMatch: RegExpExecArray | null = ROW_TITLE_REGEX.exec(rowHtml);
      if (linkMatch === null || titleMatch === null) {
        continue;
      }
      const authorMatch: RegExpExecArray | null = ROW_AUTHOR_REGEX.exec(rowHtml);
      const replyMatch: RegExpExecArray | null = ROW_REPLY_REGEX.exec(rowHtml);
      const timeMatch: RegExpExecArray | null = ROW_TIME_REGEX.exec(rowHtml);
      const replyNum: number = replyMatch !== null ? parseInt(HtmlEntityUtil.stripHtmlTags(replyMatch[1]), 10) : 0;
      const pinned: boolean = cur.classes.includes('pinned');
      const title: string = HtmlEntityUtil.stripHtmlTags(titleMatch[1]);
      if (title.length > 0) {
        out.push({
          id: linkMatch[2],
          boardId: board.slug,
          boardName: board.name,
          title: title,
          author: authorMatch !== null ? HtmlEntityUtil.stripHtmlTags(authorMatch[1]) : '',
          replyCount: !isNaN(replyNum) && replyNum >= 0 ? replyNum : 0,
          updatedAt: timeMatch !== null ? HtmlEntityUtil.stripHtmlTags(timeMatch[1]) : '',
          pinned: pinned,
          detailPath: linkMatch[1]
        });
      }
    }
    return out;
  }

  private static mergeThreads(ssr: ThreadSummary[], nuxt: ThreadSummary[]): ThreadSummary[] {
    if (ssr.length === 0) {
      return nuxt;
    }
    if (nuxt.length === 0) {
      return ssr;
    }
    const nuxtByPath: Map<string, ThreadSummary> = new Map<string, ThreadSummary>();
    for (let i = 0; i < nuxt.length; i++) {
      nuxtByPath.set(nuxt[i].detailPath, nuxt[i]);
    }
    const out: ThreadSummary[] = [];
    const seenPaths: Set<string> = new Set<string>();
    for (let i = 0; i < ssr.length; i++) {
      const s: ThreadSummary = ssr[i];
      seenPaths.add(s.detailPath);
      const n: ThreadSummary | undefined = nuxtByPath.get(s.detailPath);
      if (n !== undefined) {
        out.push({
          id: firstNonEmpty(s.id, n.id),
          boardId: firstNonEmpty(s.boardId, n.boardId),
          boardName: firstNonEmpty(s.boardName, n.boardName),
          title: firstNonEmpty(s.title, n.title),
          author: firstNonEmpty(s.author, n.author),
          replyCount: n.replyCount > 0 ? n.replyCount : s.replyCount,
          updatedAt: firstNonEmpty(n.updatedAt, s.updatedAt),
          pinned: s.pinned || n.pinned,
          detailPath: s.detailPath,
          hasAttachment: n.hasAttachment
        });
      } else {
        out.push(s);
      }
    }
    return out;
  }
}
