import { BoardInfo, HomeFeedData, ThreadSummary } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const BIG_TEN_SECTION_REGEX: RegExp = /<section\b[^>]*class\s*=\s*["'][^"']*\bbig-ten\b[^"']*["'][^>]*>([\s\S]*?)<\/section>/i;
const HOT_BOARDS_SECTION_REGEX: RegExp = /<section\b[^>]*class\s*=\s*["'][^"']*\bhot-boards\b[^"']*["'][^>]*>([\s\S]*?)<\/section>/i;
const LI_REGEX: RegExp = /<li\b[^>]*>([\s\S]*?)<\/li>/gi;
const RANK_SPAN_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\brank-digit\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;
const TOPIC_LINK_REGEX: RegExp = /<a\b[^>]*class\s*=\s*["'][^"']*\btopic-link\b[^"']*["'][^>]*href\s*=\s*["']\/boards\/([^"'?#\/]+)["'][^>]*>([\s\S]*?)<\/a>/i;
const POST_LINK_REGEX: RegExp = /<a\b[^>]*class\s*=\s*["'][^"']*\bpost-link\b[^"']*["'][^>]*href\s*=\s*["'](\/(?:topics|posts)\/(\d+)[^"']*)["'][^>]*>([\s\S]*?)<\/a>/i;
const ANY_BOARD_LINK_REGEX: RegExp = /<a\b[^>]*href\s*=\s*["']\/boards\/([^"'?#\/]+)["'][^>]*>([\s\S]*?)<\/a>/gi;

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function normalizeBoardSlug(raw: string): string {
  return raw.trim().replace(/^\/boards\//, '').split('?')[0].split('/')[0];
}

export class HomeFeedParser {
  static parse(html: string): HomeFeedData {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const ssrTopTen: ThreadSummary[] = HomeFeedParser.parseSsrTopTen(html);
    const nuxtTopTen: ThreadSummary[] = HomeFeedParser.parseNuxtTopTen(nuxtRoot);

    const topTen: ThreadSummary[] = HomeFeedParser.mergeTopTen(ssrTopTen, nuxtTopTen);
    const hotBoards: BoardInfo[] = HomeFeedParser.mergeHotBoards(
      HomeFeedParser.parseNuxtHotBoards(nuxtRoot),
      HomeFeedParser.parseSsrHotBoards(html)
    );

    return {
      topTen: topTen,
      hotBoards: hotBoards,
      fetchedAt: Date.now()
    };
  }

  private static parseSsrTopTen(html: string): ThreadSummary[] {
    const secMatch: RegExpExecArray | null = BIG_TEN_SECTION_REGEX.exec(html);
    if (secMatch === null) {
      return [];
    }
    const body: string = secMatch[1];
    const items: ThreadSummary[] = [];
    LI_REGEX.lastIndex = 0;
    let liMatch: RegExpExecArray | null = LI_REGEX.exec(body);
    let idx: number = 0;
    while (liMatch !== null) {
      idx++;
      const liHtml: string = liMatch[1];
      const postMatch: RegExpExecArray | null = POST_LINK_REGEX.exec(liHtml);
      if (postMatch === null) {
        liMatch = LI_REGEX.exec(body);
        continue;
      }
      const rankMatch: RegExpExecArray | null = RANK_SPAN_REGEX.exec(liHtml);
      const parsedRank: number = rankMatch !== null ? parseInt(HtmlEntityUtil.stripHtmlTags(rankMatch[1]), 10) : idx;
      const rank: number = !isNaN(parsedRank) && parsedRank > 0 ? parsedRank : idx;

      const boardMatch: RegExpExecArray | null = TOPIC_LINK_REGEX.exec(liHtml);
      const boardSlug: string = boardMatch !== null ? normalizeBoardSlug(boardMatch[1]) : '';
      const boardName: string = boardMatch !== null ? HtmlEntityUtil.stripHtmlTags(boardMatch[2]) : boardSlug;

      const detailPath: string = postMatch[1];
      const id: string = postMatch[2];
      const title: string = HtmlEntityUtil.stripHtmlTags(postMatch[3]);
      if (title.length > 0 && detailPath.length > 0) {
        items.push({
          id: id,
          boardId: boardSlug,
          boardName: firstNonEmpty(boardName, boardSlug),
          title: title,
          author: '',
          replyCount: 0,
          updatedAt: '',
          pinned: false,
          detailPath: detailPath,
          rank: rank
        });
      }
      liMatch = LI_REGEX.exec(body);
    }
    return items;
  }

  private static parseNuxtTopTen(root: NuxtValue): ThreadSummary[] {
    const topNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'topTen');
    if (topNode === null || topNode.kind !== 'array') {
      return [];
    }
    const list: NuxtValue[] = topNode.asArray();
    const out: ThreadSummary[] = [];
    for (let i = 0; i < list.length; i++) {
      const entry: NuxtValue = list[i];
      if (entry.kind !== 'object') {
        continue;
      }
      const title: string = firstNonEmpty(
        entry.get('title')?.asString() ?? '',
        entry.get('name')?.asString() ?? ''
      ).trim();
      const boardSlug: string = normalizeBoardSlug(firstNonEmpty(
        entry.get('boardSlug')?.asString() ?? '',
        entry.get('slug')?.asString() ?? ''
      ));
      const boardName: string = firstNonEmpty(
        entry.get('boardName')?.asString() ?? '',
        boardSlug
      ).trim();
      const topicId: string = firstNonEmpty(
        entry.get('topicId')?.asString() ?? '',
        entry.get('id')?.asString() ?? ''
      ).trim();
      const rawLink: string = firstNonEmpty(
        entry.get('link')?.asString() ?? '',
        entry.get('url')?.asString() ?? ''
      ).trim();
      const detailPath: string = rawLink.startsWith('/')
        ? rawLink
        : (topicId.length > 0 ? `/topics/${topicId}` : '');
      const replyCount: number = entry.get('replyCount')?.asNumber(
        entry.get('postCount')?.asNumber(0) ?? 0
      ) ?? 0;

      if (title.length > 0 && detailPath.length > 0) {
        out.push({
          id: firstNonEmpty(topicId, `${i + 1}`),
          boardId: boardSlug,
          boardName: firstNonEmpty(boardName, boardSlug),
          title: HtmlEntityUtil.decodeHtmlEntities(title),
          author: entry.get('author')?.asString() ?? '',
          replyCount: replyCount > 0 ? replyCount : 0,
          updatedAt: HtmlEntityUtil.formatCompactTime(entry.get('lastAt')?.asString() ?? ''),
          pinned: false,
          detailPath: detailPath,
          rank: i + 1
        });
      }
    }
    return out;
  }

  private static mergeTopTen(ssr: ThreadSummary[], nuxt: ThreadSummary[]): ThreadSummary[] {
    if (ssr.length === 0) {
      return nuxt;
    }
    if (nuxt.length === 0) {
      return ssr;
    }
    const nuxtById: Map<string, ThreadSummary> = new Map<string, ThreadSummary>();
    for (let i = 0; i < nuxt.length; i++) {
      nuxtById.set(nuxt[i].id, nuxt[i]);
    }
    const merged: ThreadSummary[] = [];
    for (let i = 0; i < ssr.length; i++) {
      const s: ThreadSummary = ssr[i];
      const n: ThreadSummary | undefined = nuxtById.get(s.id);
      if (n !== undefined) {
        merged.push({
          id: s.id,
          boardId: firstNonEmpty(s.boardId, n.boardId),
          boardName: firstNonEmpty(s.boardName, n.boardName),
          title: firstNonEmpty(s.title, n.title),
          author: firstNonEmpty(s.author, n.author),
          replyCount: n.replyCount > 0 ? n.replyCount : s.replyCount,
          updatedAt: firstNonEmpty(s.updatedAt, n.updatedAt),
          pinned: false,
          detailPath: firstNonEmpty(s.detailPath, n.detailPath),
          rank: s.rank
        });
      } else {
        merged.push(s);
      }
    }
    return merged;
  }

  private static parseNuxtHotBoards(root: NuxtValue): BoardInfo[] {
    const hotNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'hotBoards');
    if (hotNode === null || hotNode.kind !== 'array') {
      return [];
    }
    const arr: NuxtValue[] = hotNode.asArray();
    const out: BoardInfo[] = [];
    for (let i = 0; i < arr.length; i++) {
      const b: NuxtValue = arr[i];
      if (b.kind !== 'object') {
        continue;
      }
      const slug: string = normalizeBoardSlug(firstNonEmpty(
        b.get('slug')?.asString() ?? '',
        firstNonEmpty(b.get('boardSlug')?.asString() ?? '', b.get('engName')?.asString() ?? '')
      ));
      const name: string = firstNonEmpty(
        b.get('name')?.asString() ?? '',
        firstNonEmpty(b.get('boardName')?.asString() ?? '', slug)
      ).trim();
      if (slug.length > 0) {
        out.push({
          id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
          slug: slug,
          name: HtmlEntityUtil.decodeHtmlEntities(firstNonEmpty(name, slug)),
          zoneId: '',
          zoneName: '',
          description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
        });
      }
    }
    return out;
  }

  private static parseSsrHotBoards(html: string): BoardInfo[] {
    const hotMatch: RegExpExecArray | null = HOT_BOARDS_SECTION_REGEX.exec(html);
    if (hotMatch === null) {
      return [];
    }
    const body: string = hotMatch[1];
    const out: BoardInfo[] = [];
    ANY_BOARD_LINK_REGEX.lastIndex = 0;
    let m: RegExpExecArray | null = ANY_BOARD_LINK_REGEX.exec(body);
    while (m !== null) {
      const slug: string = normalizeBoardSlug(m[1]);
      const name: string = HtmlEntityUtil.stripHtmlTags(m[2]);
      if (slug.length > 0 && name.length > 0 && slug !== 'new') {
        out.push({
          id: slug,
          slug: slug,
          name: name,
          zoneId: '',
          zoneName: '',
          description: ''
        });
      }
      m = ANY_BOARD_LINK_REGEX.exec(body);
    }
    return out;
  }

  private static mergeHotBoards(primary: BoardInfo[], fallback: BoardInfo[]): BoardInfo[] {
    const seen: Set<string> = new Set<string>();
    const out: BoardInfo[] = [];
    const pushList = (list: BoardInfo[]): void => {
      for (let i = 0; i < list.length; i++) {
        const b: BoardInfo = list[i];
        const key: string = b.slug.toLowerCase();
        if (key.length > 0 && !seen.has(key)) {
          seen.add(key);
          out.push(b);
        }
      }
    };
    pushList(primary);
    pushList(fallback);
    return out;
  }
}
