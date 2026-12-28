import { PostAttachment, PostFloor, SafeLogger, ThreadDetailPage } from '@pkubbs/common_core';
import { BbsHtmlToBlocks } from './BbsHtmlToBlocks';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const HEADER_TITLE_REGEX: RegExp = /<header\b[^>]*>[\s\S]*?<h3\b[^>]*>([\s\S]*?)<\/h3>/i;
const VIEW_FULL_POST_REGEX: RegExp = /<a\b[^>]*class\s*=\s*["'][^"']*\bview-full-post\b[^"']*["'][^>]*href\s*=\s*["'](\/topics\/\d+[^"']*)["']/i;
const BREADCRUMB_BOARD_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bbreadcrumb-trail\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;
const BOARD_LINK_REGEX: RegExp = /<a\b[^>]*href\s*=\s*["']\/boards\/([^"'?#\/]+)["'][^>]*>([\s\S]*?)<\/a>/i;
const IMG_TAG_REGEX: RegExp = /<img\b([^>]*)>/gi;
const ATTR_SRC_REGEX: RegExp = /\b(?:src|data-src)\s*=\s*["']([^"']+)["']/i;
const ATTR_CLASS_REGEX: RegExp = /\bclass\s*=\s*["']([^"']+)["']/i;
const POST_CARD_SPLIT_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bpost-card\b[^"']*["'][^>]*>/i;
const POST_ID_ANCHOR_REGEX: RegExp = /id\s*=\s*["']post-(\d+)["']/i;
const USERNAME_REGEX: RegExp = /<p\b[^>]*class\s*=\s*["'][^"']*\busername\b[^"']*["'][^>]*>([\s\S]*?)<\/p>/i;
const RICH_CONTENT_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bbbs-rich-content\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i;
const IMAGE_EXT_REGEX: RegExp = /\.(?:jpe?g|png|gif|webp|bmp)(?:\?.*)?$/i;

interface ParsedMediaBundle {
  attachments: PostAttachment[];
  imageUrls: string[];
}

interface SsrPostMeta {
  postId: string;
  author: string;
  avatarUrl: string;
  isOp: boolean;
  bodyText: string;
  imageUrls: string[];
}

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function stripQueryFromTopicPath(rawHref: string): string {
  const qIdx: number = rawHref.indexOf('?');
  return qIdx >= 0 ? rawHref.substring(0, qIdx) : rawHref;
}

function isUsableAvatarUrl(rawUrl: string): boolean {
  const trimmed: string = rawUrl.trim();
  if (trimmed.length === 0) {
    return false;
  }
  const lower: string = trimmed.toLowerCase();
  if (lower.startsWith('data:image/') || lower.startsWith('javascript:') ||
    lower.includes('/_nuxt/') || lower.includes('/v2/images/') ||
    lower.includes('iconfont') || lower.endsWith('.svg') ||
    lower.endsWith('.ico') || lower.includes('avatar-frame')) {
    return false;
  }
  return lower.startsWith('/') || lower.startsWith('https://') || lower.startsWith('http://');
}

function isUsableContentImageUrl(rawUrl: string): boolean {
  if (!isUsableAvatarUrl(rawUrl)) {
    return false;
  }
  const lower: string = rawUrl.trim().toLowerCase();
  if (lower.includes('/media/avatars/') || lower.includes('/static/icon')) {
    return false;
  }
  const isSameOriginOrRelative: boolean = lower.startsWith('/') ||
    lower.startsWith('https://bbs.pku.edu.cn/') ||
    lower.startsWith('http://bbs.pku.edu.cn/');
  if (isSameOriginOrRelative) {
    const pathPart: string = lower.startsWith('/')
      ? lower
      : lower.substring(lower.indexOf('/', lower.indexOf('://') + 3));
    if (pathPart.startsWith('/v2/images/') ||
      pathPart.startsWith('/images/') ||
      pathPart.startsWith('/icons/') ||
      pathPart.startsWith('/assets/') ||
      pathPart.startsWith('/static/')) {
      return false;
    }
  }
  return true;
}

function trimPostCardTail(cardHtml: string): string {
  const lower: string = cardHtml.toLowerCase();
  const markers: string[] = [
    '</main>',
    '<footer',
    '<script',
    'id="__nuxt_data__"',
    'class="pagination',
    'class="pager',
    'class="quick-reply',
    'class="reply-box',
    'class="floating',
    'class="float-'
  ];
  let cutoff: number = cardHtml.length;
  for (let i = 0; i < markers.length; i++) {
    const idx: number = lower.indexOf(markers[i]);
    if (idx >= 0 && idx < cutoff) {
      cutoff = idx;
    }
  }
  return cutoff < cardHtml.length ? cardHtml.substring(0, cutoff) : cardHtml;
}

function normalizeImageUrl(rawUrl: string): string {
  const trimmed: string = rawUrl.trim();
  if (trimmed.startsWith('//')) {
    return `https:${trimmed}`;
  }
  if (trimmed.startsWith('http://bbs.pku.edu.cn')) {
    return `https://${trimmed.substring(7)}`;
  }
  return trimmed;
}

function extractAvatarFromHtml(cardHtml: string): string {
  IMG_TAG_REGEX.lastIndex = 0;
  let m: RegExpExecArray | null = IMG_TAG_REGEX.exec(cardHtml);
  while (m !== null) {
    const attrs: string = m[1];
    const clsM: RegExpExecArray | null = ATTR_CLASS_REGEX.exec(attrs);
    const cls: string = clsM !== null ? clsM[1].toLowerCase() : '';
    if (cls.includes('portrait') || cls.includes('avatar')) {
      const srcM: RegExpExecArray | null = ATTR_SRC_REGEX.exec(attrs);
      if (srcM !== null) {
        const u: string = normalizeImageUrl(srcM[1]);
        if (isUsableAvatarUrl(u)) {
          return u;
        }
      }
    }
    m = IMG_TAG_REGEX.exec(cardHtml);
  }
  return '';
}

function extractContentImagesFromHtml(html: string): string[] {
  const urls: string[] = [];
  const seen: Set<string> = new Set<string>();
  IMG_TAG_REGEX.lastIndex = 0;
  let m: RegExpExecArray | null = IMG_TAG_REGEX.exec(html);
  while (m !== null) {
    const attrs: string = m[1];
    const clsM: RegExpExecArray | null = ATTR_CLASS_REGEX.exec(attrs);
    const cls: string = clsM !== null ? clsM[1].toLowerCase() : '';
    if (cls.includes('portrait') || cls.includes('avatar')) {
      m = IMG_TAG_REGEX.exec(html);
      continue;
    }
    const srcM: RegExpExecArray | null = ATTR_SRC_REGEX.exec(attrs);
    if (srcM !== null) {
      const candidate: string = normalizeImageUrl(HtmlEntityUtil.decodeHtmlEntities(srcM[1]));
      if (isUsableContentImageUrl(candidate) && !seen.has(candidate)) {
        seen.add(candidate);
        urls.push(candidate);
      }
    }
    m = IMG_TAG_REGEX.exec(html);
  }
  return urls;
}

function maskImgHint(url: string): string {
  const lower: string = url.toLowerCase();
  if (lower.startsWith('https://') || lower.startsWith('http://')) {
    const schemeEnd: number = url.indexOf('://') + 3;
    const slashIdx: number = url.indexOf('/', schemeEnd);
    const host: string = slashIdx >= 0 ? url.substring(0, slashIdx) : url;
    const rest: string = slashIdx >= 0 ? url.substring(slashIdx) : '';
    return `${host}${rest.split('/').slice(0, 3).join('/').replace(/\/\d+/g, '/<num>')}`;
  }
  return url.split('/').slice(0, 3).join('/').replace(/\/\d+/g, '/<num>');
}

const INLINE_QUOTE_MARKER_REGEX: RegExp = /^\s*(?:\u3010\s*\u5728\s+.+?\s*\u7684(?:\u5927\u4f5c|\u5e16\u5b50)\u4e2d\u63d0\u5230\s*[:\uff1a]\s*\u3011|.+?\s*\u5728\s*.+?\s*\u7684(?:\u5e16\u5b50|\u5927\u4f5c)\u4e2d\u63d0\u5230\s*[:\uff1a])\s*$/i;
const READING_QUOTE_DIV_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\breading-quote\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/gi;
const BLOCKQUOTE_TAG_REGEX: RegExp = /<blockquote\b[^>]*>([\s\S]*?)<\/blockquote>/gi;
const QUOTEHEAD_P_REGEX: RegExp = /<p\b[^>]*class\s*=\s*["'][^"']*\bquotehead\b[^"']*["'][^>]*>[\s\S]*?<\/p>/gi;
const BLOCKQUOTE_P_REGEX: RegExp = /<p\b[^>]*class\s*=\s*["'][^"']*\bblockquote\b[^"']*["'][^>]*>([\s\S]*?)<\/p>/gi;

interface SplitBodyQuoteResult {
  bodyText: string;
  inlineQuote: string;
}

function splitPlainTextInlineQuote(text: string): SplitBodyQuoteResult {
  if (text.length === 0) {
    return { bodyText: '', inlineQuote: '' };
  }
  const lines: string[] = text.split('\n');
  let markerIdx: number = -1;
  for (let i = 0; i < lines.length; i++) {
    if (INLINE_QUOTE_MARKER_REGEX.test(lines[i])) {
      markerIdx = i;
      break;
    }
  }
  if (markerIdx < 0) {
    return { bodyText: text.trim(), inlineQuote: '' };
  }
  const bodyPart: string = lines.slice(0, markerIdx).join('\n').trim();
  const markerLine: string = lines[markerIdx].trim();
  const quoteLines: string[] = [];
  for (let i = markerIdx + 1; i < lines.length; i++) {
    const trimmedLine: string = lines[i].trim();
    if (trimmedLine.length > 0) {
      quoteLines.push(lines[i].replace(/^\s*:\s?/, '').replace(/\s+$/g, ''));
    }
  }
  // Extract author cleanly from "author 在 ... 的帖子中提到："
  const authorMatch: RegExpExecArray | null = /^(.+?)\s*\u5728\s*.+?\s*\u7684(?:\u5e16\u5b50|\u5927\u4f5c)\u4e2d\u63d0\u5230\s*[:\uff1a]/i.exec(markerLine);
  const authorName: string = authorMatch !== null ? authorMatch[1].trim() : '';
  const quotedBody: string = quoteLines.join('\n').trim();
  const inlineQuote: string = quotedBody.length > 0
    ? (authorName.length > 0 ? `${authorName}: ${quotedBody}` : quotedBody)
    : '';
  return {
    bodyText: bodyPart,
    inlineQuote: inlineQuote
  };
}

function splitBodyAndInlineQuote(rawHtml: string, rawBodyFallback: string): SplitBodyQuoteResult {
  const quoteChunks: string[] = [];
  let strippedHtml: string = rawHtml;
  if (rawHtml.length > 0) {
    READING_QUOTE_DIV_REGEX.lastIndex = 0;
    strippedHtml = strippedHtml.replace(READING_QUOTE_DIV_REGEX, (_match: string, inner: string): string => {
      const cleaned: string = HtmlEntityUtil.htmlToReadableText(inner);
      if (cleaned.length > 0) {
        const splitInner: SplitBodyQuoteResult = splitPlainTextInlineQuote(cleaned);
        quoteChunks.push(splitInner.inlineQuote.length > 0 ? splitInner.inlineQuote : cleaned);
      }
      return '\n';
    });
    BLOCKQUOTE_TAG_REGEX.lastIndex = 0;
    strippedHtml = strippedHtml.replace(BLOCKQUOTE_TAG_REGEX, (_match: string, inner: string): string => {
      const cleaned: string = HtmlEntityUtil.htmlToReadableText(inner);
      if (cleaned.length > 0) {
        quoteChunks.push(cleaned);
      }
      return '\n';
    });
    QUOTEHEAD_P_REGEX.lastIndex = 0;
    strippedHtml = strippedHtml.replace(QUOTEHEAD_P_REGEX, '\n');
    BLOCKQUOTE_P_REGEX.lastIndex = 0;
    strippedHtml = strippedHtml.replace(BLOCKQUOTE_P_REGEX, (_match: string, inner: string): string => {
      const cleaned: string = HtmlEntityUtil.htmlToReadableText(inner);
      if (cleaned.length > 0) {
        quoteChunks.push(cleaned);
      }
      return '\n';
    });
  }

  const candidateText: string = strippedHtml.length > 0
    ? HtmlEntityUtil.htmlToReadableText(BbsHtmlToBlocks.extractLatexFromKatexHtml(strippedHtml))
    : rawBodyFallback;
  const plainSplit: SplitBodyQuoteResult = splitPlainTextInlineQuote(candidateText);
  if (plainSplit.inlineQuote.length > 0) {
    quoteChunks.push(plainSplit.inlineQuote);
  }
  return {
    bodyText: plainSplit.bodyText,
    inlineQuote: quoteChunks.join('\n').trim()
  };
}

function extractQuoteText(post: NuxtValue): string {
  const candidateKeys: string[] = ['quote', 'replyQuote', 'rootQuote'];
  for (let i = 0; i < candidateKeys.length; i++) {
    const q: NuxtValue | null = post.get(candidateKeys[i]);
    if (q === null || q.isNull()) {
      continue;
    }
    if (q.kind === 'string') {
      const cleaned: string = HtmlEntityUtil.htmlToReadableText(q.asString());
      if (cleaned.length > 0) {
        const splitQ: SplitBodyQuoteResult = splitPlainTextInlineQuote(cleaned);
        return splitQ.inlineQuote.length > 0 ? splitQ.inlineQuote : cleaned;
      }
    } else if (q.kind === 'object') {
      const author: string = firstNonEmpty(
        q.get('author')?.asString() ?? '',
        firstNonEmpty(q.get('nickname')?.asString() ?? '', q.get('username')?.asString() ?? '')
      ).trim();

      // Verified ReadingQuote schema (`B_1BWyBz.js`): { postId, author, lines: string[], html?, notice? }
      const notice: string = (q.get('notice')?.asString() ?? '').trim();
      let cleaned: string = '';
      if (notice.length > 0) {
        cleaned = HtmlEntityUtil.decodeHtmlEntities(notice).trim();
      } else {
        const linesNode: NuxtValue | null = q.get('lines');
        if (linesNode !== null && linesNode.kind === 'array') {
          const lineItems: NuxtValue[] = linesNode.asArray();
          const joinedLines: string[] = [];
          for (let j = 0; j < lineItems.length; j++) {
            const li: NuxtValue = lineItems[j];
            if (li.kind === 'string') {
              const decoded: string = HtmlEntityUtil.decodeHtmlEntities(li.asString()).trim();
              if (decoded.length > 0 && !INLINE_QUOTE_MARKER_REGEX.test(decoded)) {
                joinedLines.push(decoded);
              }
            }
          }
          cleaned = joinedLines.join('\n').trim();
        }
        if (cleaned.length === 0) {
          const rawHtml: string = firstNonEmpty(
            q.get('html')?.asString() ?? '',
            firstNonEmpty(q.get('content')?.asString() ?? '', q.get('text')?.asString() ?? '')
          );
          cleaned = HtmlEntityUtil.htmlToReadableText(rawHtml);
        }
      }
      if (cleaned.length > 0) {
        const cleanAuthor: string = HtmlEntityUtil.decodeHtmlEntities(author);
        return cleanAuthor.length > 0 ? `${cleanAuthor}: ${cleaned}` : cleaned;
      }
    }
  }
  return '';
}

function extractQuotePostId(post: NuxtValue): string {
  const q: NuxtValue | null = post.get('quote');
  if (q !== null && q.kind === 'object') {
    const pid: string = (q.get('postId')?.asString() ?? '').trim();
    if (pid.length > 0 && pid !== '0') {
      return pid;
    }
  }
  return '';
}

function extractBodyText(post: NuxtValue): string {
  const rawHtml: string = post.get('html')?.asString() ?? '';
  if (rawHtml.length > 0) {
    const fromHtml: string = HtmlEntityUtil.htmlToReadableText(BbsHtmlToBlocks.extractLatexFromKatexHtml(rawHtml));
    if (fromHtml.length > 0) {
      return fromHtml;
    }
  }
  const linesNode: NuxtValue | null = post.get('lines');
  if (linesNode !== null && linesNode.kind === 'array') {
    const arr: NuxtValue[] = linesNode.asArray();
    const out: string[] = [];
    for (let i = 0; i < arr.length; i++) {
      const item: NuxtValue = arr[i];
      if (item.kind === 'string') {
        out.push(HtmlEntityUtil.decodeHtmlEntities(item.asString()));
      } else if (item.kind === 'object') {
        const lineText: string = firstNonEmpty(
          item.get('text')?.asString() ?? '',
          item.get('content')?.asString() ?? ''
        );
        out.push(HtmlEntityUtil.htmlToReadableText(lineText));
      }
    }
    const joined: string = out.join('\n').trim();
    if (joined.length > 0) {
      return joined;
    }
  }
  return HtmlEntityUtil.htmlToReadableText(post.get('excerpt')?.asString() ?? '');
}

interface UserIdentity {
  author: string;
  avatarUrl: string;
}

function extractAuthorAndAvatar(post: NuxtValue): UserIdentity {
  let author: string = '';
  let avatarUrl: string = '';
  const userKeys: string[] = ['user', 'owner', 'author', 'poster', 'creator'];
  for (let i = 0; i < userKeys.length; i++) {
    const u: NuxtValue | null = post.get(userKeys[i]);
    if (u === null || u.isNull()) {
      continue;
    }
    if (u.kind === 'object') {
      if (author.length === 0) {
        const rawAuthor: string = firstNonEmpty(
          u.get('username')?.asString() ?? '',
          firstNonEmpty(u.get('nickname')?.asString() ?? '', u.get('name')?.asString() ?? '')
        ).trim();
        if (rawAuthor.length > 0) {
          author = HtmlEntityUtil.decodeHtmlEntities(rawAuthor);
        }
      }
      if (avatarUrl.length === 0) {
        const rawAv: string = firstNonEmpty(
          u.get('avatarUrl')?.asString() ?? '',
          firstNonEmpty(u.get('avatar')?.asString() ?? '', u.get('portrait')?.asString() ?? '')
        ).trim();
        if (rawAv.length > 0) {
          avatarUrl = normalizeImageUrl(rawAv);
        }
      }
    } else if (u.kind === 'string' && author.length === 0) {
      const s: string = u.asString().trim();
      if (s.length > 0) {
        author = HtmlEntityUtil.decodeHtmlEntities(s);
      }
    }
  }
  if (author.length === 0) {
    const directAuthor: string = firstNonEmpty(
      post.get('username')?.asString() ?? '',
      firstNonEmpty(post.get('nickname')?.asString() ?? '', post.get('name')?.asString() ?? '')
    ).trim();
    if (directAuthor.length > 0) {
      author = HtmlEntityUtil.decodeHtmlEntities(directAuthor);
    }
  }
  if (avatarUrl.length === 0) {
    const directAv: string = firstNonEmpty(
      post.get('avatarUrl')?.asString() ?? '',
      firstNonEmpty(post.get('avatar')?.asString() ?? '', post.get('portrait')?.asString() ?? '')
    ).trim();
    if (directAv.length > 0) {
      avatarUrl = normalizeImageUrl(directAv);
    }
  }
  return { author: author, avatarUrl: avatarUrl };
}

function parseAllSsrPostCards(html: string): SsrPostMeta[] {
  const startIdx: number = html.indexOf('class="card-list"');
  const slice: string = startIdx >= 0 ? html.substring(startIdx) : html;
  const chunks: string[] = slice.split(POST_CARD_SPLIT_REGEX);
  if (chunks.length <= 1) {
    return [];
  }
  const list: SsrPostMeta[] = [];
  for (let i = 1; i < chunks.length; i++) {
    const card: string = trimPostCardTail(chunks[i]);
    const idMatch: RegExpExecArray | null = POST_ID_ANCHOR_REGEX.exec(card);
    const userMatch: RegExpExecArray | null = USERNAME_REGEX.exec(card);
    const contentMatch: RegExpExecArray | null = RICH_CONTENT_REGEX.exec(card);
    const isOp: boolean = card.includes('class="lz-tag"');
    const postId: string = idMatch !== null ? idMatch[1] : '';
    const author: string = userMatch !== null ? HtmlEntityUtil.stripHtmlTags(userMatch[1]) : '';
    const avatarUrl: string = extractAvatarFromHtml(card);
    const bodyHtml: string = contentMatch !== null ? contentMatch[1] : '';
    const splitSsr: SplitBodyQuoteResult = splitBodyAndInlineQuote(bodyHtml, '');
    // Scan the whole card (excluding nav/portrait) so attachments rendered outside .bbs-rich-content are caught too!
    const imageUrls: string[] = extractContentImagesFromHtml(card);
    list.push({
      postId: postId,
      author: author,
      avatarUrl: avatarUrl,
      isOp: isOp,
      bodyText: splitSsr.bodyText,
      imageUrls: imageUrls
    });
  }
  return list;
}

export class ThreadDetailParser {
  static parse(html: string, requestedDetailPath: string, requestedPage: number): ThreadDetailPage {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const ssrMetaList: SsrPostMeta[] = parseAllSsrPostCards(html);
    const ssrMetaByPostId: Map<string, SsrPostMeta> = new Map<string, SsrPostMeta>();
    for (let i = 0; i < ssrMetaList.length; i++) {
      if (ssrMetaList[i].postId.length > 0) {
        ssrMetaByPostId.set(ssrMetaList[i].postId, ssrMetaList[i]);
      }
    }

    // 1. Board metadata (Nuxt + breadcrumb fallback)
    let boardSlug: string = '';
    let boardName: string = '';
    const boardNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'board');
    if (boardNode !== null && boardNode.kind === 'object') {
      boardSlug = firstNonEmpty(
        boardNode.get('slug')?.asString() ?? '',
        boardNode.get('engName')?.asString() ?? ''
      ).trim();
      boardName = HtmlEntityUtil.decodeHtmlEntities(
        firstNonEmpty(boardNode.get('name')?.asString() ?? '', boardSlug)
      ).trim();
    }
    if (boardSlug.length === 0) {
      const bcMatch: RegExpExecArray | null = BREADCRUMB_BOARD_REGEX.exec(html);
      if (bcMatch !== null) {
        const bLink: RegExpExecArray | null = BOARD_LINK_REGEX.exec(bcMatch[1]);
        if (bLink !== null) {
          boardSlug = bLink[1].trim();
          boardName = firstNonEmpty(HtmlEntityUtil.stripHtmlTags(bLink[2]), boardSlug);
        }
      }
    }

    // 2. Full topic link (for single-post /posts/<num> pages)
    const fullMatch: RegExpExecArray | null = VIEW_FULL_POST_REGEX.exec(html);
    const fullTopicPath: string = fullMatch !== null ? stripQueryFromTopicPath(fullMatch[1]) : '';

    // 3. Pagination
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

    // 4. Parse posts from Nuxt & merge with SSR post-card metadata (authors, avatars, images)
    let isSinglePost: boolean = requestedDetailPath.startsWith('/posts/');
    let posts: PostFloor[] = ThreadDetailParser.parseNuxtPostsArray(nuxtRoot, currentPage, ssrMetaByPostId, ssrMetaList);
    let samplePostKeys: string[] = ThreadDetailParser.readFirstPostKeys(nuxtRoot);

    if (posts.length === 0) {
      const singleMeta: SsrPostMeta | undefined = ssrMetaList.length > 0 ? ssrMetaList[0] : undefined;
      const single: PostFloor | null = ThreadDetailParser.parseNuxtSinglePost(nuxtRoot, ssrMetaByPostId, singleMeta);
      if (single !== null) {
        posts = [single];
        isSinglePost = true;
      }
    }
    if (posts.length === 0) {
      posts = ThreadDetailParser.buildFloorsFromSsr(ssrMetaList, currentPage);
    }

    // 5. Title extraction
    let title: string = '';
    const titleNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'title');
    if (titleNode !== null && titleNode.kind === 'string') {
      title = HtmlEntityUtil.decodeHtmlEntities(titleNode.asString()).trim();
    }
    if (title.length === 0) {
      const h3Match: RegExpExecArray | null = HEADER_TITLE_REGEX.exec(html);
      if (h3Match !== null) {
        title = HtmlEntityUtil.stripHtmlTags(h3Match[1]);
      }
    }

    // Log strictly non-PII diagnostic summary for quick debugging
    let authorCount: number = 0;
    let avatarCount: number = 0;
    let imgCount: number = 0;
    let attCount: number = 0;
    let parentCount: number = 0;
    const hintSet: Set<string> = new Set<string>();
    for (let i = 0; i < posts.length; i++) {
      const p: PostFloor = posts[i];
      if (p.author.length > 0) {
        authorCount++;
      }
      if (p.avatarUrl.length > 0) {
        avatarCount++;
      }
      if (p.parentPostId.length > 0) {
        parentCount++;
      }
      imgCount += p.imageUrls.length;
      attCount += p.attachments.length;
      for (let j = 0; j < p.imageUrls.length && hintSet.size < 4; j++) {
        hintSet.add(maskImgHint(p.imageUrls[j]));
      }
    }
    const hints: string[] = [];
    hintSet.forEach((h: string) => {
      hints.push(h);
    });
    SafeLogger.info(
      `[DATA] Thread meta: floors=${posts.length} authors=${authorCount} avatars=${avatarCount} ` +
      `parents=${parentCount} imgs=${imgCount} atts=${attCount} ` +
      `postKeys=[${samplePostKeys.slice(0, 18).join(',')}] imgHints=[${hints.join(',')}]`
    );

    const hasMore: boolean = !isSinglePost && totalPages > currentPage;
    const topicNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'topic');
    let topicId: string = '';
    if (topicNode !== null && topicNode.kind === 'object') {
      topicId = (topicNode.get('id')?.asString() ?? '').trim();
    }
    if (topicId.length === 0) {
      const mTopic: RegExpExecArray | null = /\/topics\/(\d+)/.exec(firstNonEmpty(fullTopicPath, requestedDetailPath));
      if (mTopic !== null) {
        topicId = mTopic[1];
      }
    }
    const locked: boolean = (topicNode !== null && topicNode.kind === 'object'
      ? (topicNode.get('locked')?.asBoolean(false) ?? false)
      : false);
    const noReply: boolean = (topicNode !== null && topicNode.kind === 'object'
      ? ((topicNode.get('noReply')?.asBoolean(false) ?? false) || (topicNode.get('rootNoReply')?.asBoolean(false) ?? false))
      : false);
    const accessNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'access');
    const boardAnonymous: boolean = (boardNode !== null && boardNode.kind === 'object'
      ? (boardNode.get('anonymous')?.asBoolean(false) ?? false)
      : false) || (accessNode !== null && accessNode.kind === 'object'
        ? (accessNode.get('anonymous')?.asBoolean(false) ?? false)
        : false);
    const canReply: boolean = !locked && !noReply &&
      (posts.length === 0 ? true : (posts[0].canReply !== false));

    return {
      title: title,
      boardSlug: boardSlug,
      boardName: firstNonEmpty(boardName, boardSlug),
      detailPath: requestedDetailPath,
      fullTopicPath: fullTopicPath,
      isSinglePost: isSinglePost,
      posts: posts,
      currentPage: currentPage,
      totalPages: totalPages,
      hasMore: hasMore,
      fetchedAt: Date.now(),
      topicId: topicId,
      canReply: canReply,
      locked: locked,
      noReply: noReply,
      boardAnonymous: boardAnonymous
    };
  }

  private static readFirstPostKeys(root: NuxtValue): string[] {
    const postsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'posts');
    if (postsNode !== null && postsNode.kind === 'array') {
      const arr: NuxtValue[] = postsNode.asArray();
      if (arr.length > 0 && arr[0].kind === 'object') {
        return arr[0].keys();
      }
    }
    const singleNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'post');
    if (singleNode !== null && singleNode.kind === 'object') {
      return singleNode.keys();
    }
    return [];
  }

  private static parsePostObject(
    post: NuxtValue,
    fallbackFloor: number,
    ssrMeta: SsrPostMeta | undefined
  ): PostFloor | null {
    if (post.kind !== 'object') {
      return null;
    }
    const postId: string = firstNonEmpty(
      post.get('id')?.asString() ?? '',
      post.get('postId')?.asString() ?? ''
    ).trim();
    const rawFloor: number = post.get('floor')?.asNumber(-1) ?? -1;
    const floorNumber: number = rawFloor >= 0 ? rawFloor : fallbackFloor;
    const isTopic: boolean = post.get('isTopic')?.asBoolean(false) ?? false;
    const isOp: boolean = post.get('isOp')?.asBoolean(isTopic || floorNumber === 0) ??
      (isTopic || floorNumber === 0 || (ssrMeta !== undefined && ssrMeta.isOp));

    const identity: UserIdentity = extractAuthorAndAvatar(post);
    const author: string = firstNonEmpty(identity.author, ssrMeta !== undefined ? ssrMeta.author : '');
    const avatarUrl: string = firstNonEmpty(identity.avatarUrl, ssrMeta !== undefined ? ssrMeta.avatarUrl : '');

    const timestamp: string = HtmlEntityUtil.formatCompactTime(post.get('createdAt')?.asString() ?? '');
    const ipRegion: string = HtmlEntityUtil.decodeHtmlEntities(post.get('ipRegion')?.asString() ?? '').trim();
    const likes: number = post.get('likes')?.asNumber(0) ?? 0;
    const dislikes: number = post.get('dislikes')?.asNumber(0) ?? 0;
    const userReactionRaw: string = (post.get('reaction')?.asString() ?? 'none').trim().toLowerCase();
    const userReaction: string = (userReactionRaw === 'like' || userReactionRaw === 'dislike') ? userReactionRaw : 'none';
    const canReactExplicit: NuxtValue | null = post.get('canReact');
    const canReact: boolean = canReactExplicit !== null && canReactExplicit.kind === 'boolean'
      ? canReactExplicit.asBoolean(true)
      : true;
    const showReactionsExplicit: NuxtValue | null = post.get('showReactions');
    const showReactions: boolean = showReactionsExplicit !== null && showReactionsExplicit.kind === 'boolean'
      ? showReactionsExplicit.asBoolean(true)
      : true;
    const postTitle: string = HtmlEntityUtil.decodeHtmlEntities((post.get('title')?.asString() ?? '').trim());
    const canReplyExplicit: NuxtValue | null = post.get('canReply');
    const floorCanReply: boolean = canReplyExplicit !== null && canReplyExplicit.kind === 'boolean'
      ? canReplyExplicit.asBoolean(true)
      : true;

    const canEditExplicit: NuxtValue | null = post.get('canEdit');
    const canEdit: boolean = canEditExplicit !== null && canEditExplicit.kind === 'boolean'
      ? canEditExplicit.asBoolean(false)
      : false;
    const canDeleteExplicit: NuxtValue | null = post.get('canDelete');
    const canDelete: boolean = canDeleteExplicit !== null && canDeleteExplicit.kind === 'boolean'
      ? canDeleteExplicit.asBoolean(false)
      : false;
    const deleted: boolean = post.get('deleted')?.asBoolean(false) ?? false;
    const marked: boolean = post.get('marked')?.asBoolean(false) ?? false;
    const undeletable: boolean = post.get('undeletable')?.asBoolean(false) ?? false;

    const rawHtml: string = post.get('html')?.asString() ?? '';
    const cleanedBodyHtml: string = BbsHtmlToBlocks.stripInlineQuoteFromHtml(rawHtml);
    const rawFallbackBody: string = extractBodyText(post);
    const bodySplit: SplitBodyQuoteResult = splitBodyAndInlineQuote(
      rawHtml,
      firstNonEmpty(rawFallbackBody, ssrMeta !== undefined ? ssrMeta.bodyText : '')
    );
    const bodyText: string = bodySplit.bodyText;
    const structuredQuote: string = extractQuoteText(post);
    const quotedText: string = firstNonEmpty(structuredQuote, bodySplit.inlineQuote);

    const explicitParentId: string = firstNonEmpty(
      post.get('parentPostId')?.asString() ?? '',
      firstNonEmpty(post.get('replyToPostId')?.asString() ?? '', post.get('quotePostId')?.asString() ?? '')
    ).trim();
    const quotePostId: string = extractQuotePostId(post);
    const parentPostId: string = (explicitParentId.length > 0 && explicitParentId !== '0')
      ? explicitParentId
      : quotePostId;
    const rootPostId: string = (post.get('rootPostId')?.asString() ?? '').trim();

    const media: ParsedMediaBundle = ThreadDetailParser.buildMediaBundle(post, ssrMeta);

    if (bodyText.length === 0 && quotedText.length === 0 && media.imageUrls.length === 0 &&
      media.attachments.length === 0 && postId.length === 0) {
      return null;
    }
    return {
      postId: firstNonEmpty(postId, `${floorNumber}`),
      floorNumber: floorNumber,
      author: author,
      avatarUrl: avatarUrl,
      isOp: isOp,
      timestamp: timestamp,
      ipRegion: ipRegion,
      bodyText: bodyText,
      quotedText: quotedText,
      parentPostId: parentPostId === '0' ? '' : parentPostId,
      rootPostId: rootPostId === '0' ? '' : rootPostId,
      likes: likes > 0 ? likes : 0,
      dislikes: dislikes > 0 ? dislikes : 0,
      imageUrls: media.imageUrls,
      attachments: media.attachments,
      canReply: floorCanReply,
      postTitle: postTitle,
      userReaction: userReaction,
      canReact: canReact,
      showReactions: showReactions,
      bodyHtml: cleanedBodyHtml,
      canEdit: canEdit,
      canDelete: canDelete,
      deleted: deleted,
      marked: marked,
      undeletable: undeletable
    };
  }

  private static buildMediaBundle(post: NuxtValue, ssrMeta: SsrPostMeta | undefined): ParsedMediaBundle {
    const attachments: PostAttachment[] = [];
    const imageUrls: string[] = [];
    const seenUrls: Set<string> = new Set<string>();

    const addImage = (rawUrl: string): void => {
      const normalized: string = normalizeImageUrl(rawUrl);
      if (isUsableContentImageUrl(normalized) && !seenUrls.has(normalized)) {
        seenUrls.add(normalized);
        imageUrls.push(normalized);
      }
    };

    const attNode: NuxtValue | null = post.get('attachments');
    if (attNode !== null && attNode.kind === 'array') {
      const list: NuxtValue[] = attNode.asArray();
      for (let i = 0; i < list.length; i++) {
        const a: NuxtValue = list[i];
        if (a.kind !== 'object') {
          continue;
        }
        const id: string = (a.get('id')?.asString() ?? '').trim();
        const filename: string = HtmlEntityUtil.decodeHtmlEntities(
          firstNonEmpty(a.get('filename')?.asString() ?? '', a.get('name')?.asString() ?? '')
        ).trim();
        const rawUrl: string = firstNonEmpty(
          a.get('url')?.asString() ?? '',
          firstNonEmpty(
            a.get('path')?.asString() ?? '',
            firstNonEmpty(
              a.get('src')?.asString() ?? '',
              firstNonEmpty(
                a.get('fileUrl')?.asString() ?? '',
                firstNonEmpty(a.get('downloadUrl')?.asString() ?? '', a.get('thumbUrl')?.asString() ?? '')
              )
            )
          )
        ).trim();
        const url: string = normalizeImageUrl(rawUrl.length > 0
          ? rawUrl
          : (id.length > 0 ? `/media/attachments/${id}` : ''));
        const isImgExplicit: NuxtValue | null = a.get('isImage');
        const isImage: boolean = isImgExplicit !== null && isImgExplicit.kind === 'boolean'
          ? isImgExplicit.asBoolean(false)
          : (IMAGE_EXT_REGEX.test(filename) || IMAGE_EXT_REGEX.test(url));
        if (url.length > 0) {
          attachments.push({
            id: firstNonEmpty(id, `${i + 1}`),
            filename: firstNonEmpty(filename, id),
            url: url,
            isImage: isImage
          });
          if (isImage) {
            addImage(url);
          }
        }
      }
    }

    const rawHtml: string = post.get('html')?.asString() ?? '';
    if (rawHtml.length > 0) {
      const htmlImgs: string[] = extractContentImagesFromHtml(rawHtml);
      for (let i = 0; i < htmlImgs.length; i++) {
        addImage(htmlImgs[i]);
      }
    }

    if (ssrMeta !== undefined) {
      for (let i = 0; i < ssrMeta.imageUrls.length; i++) {
        addImage(ssrMeta.imageUrls[i]);
      }
    }
    return { attachments: attachments, imageUrls: imageUrls };
  }

  private static parseNuxtPostsArray(
    root: NuxtValue,
    currentPage: number,
    ssrMetaByPostId: Map<string, SsrPostMeta>,
    ssrMetaList: SsrPostMeta[]
  ): PostFloor[] {
    const postsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'posts');
    if (postsNode === null || postsNode.kind !== 'array') {
      return [];
    }
    const arr: NuxtValue[] = postsNode.asArray();
    const out: PostFloor[] = [];
    for (let i = 0; i < arr.length; i++) {
      const fallbackFloor: number = currentPage <= 1 ? i : (currentPage - 1) * 20 + i;
      const item: NuxtValue = arr[i];
      const pid: string = item.kind === 'object'
        ? firstNonEmpty(item.get('id')?.asString() ?? '', item.get('postId')?.asString() ?? '').trim()
        : '';
      const meta: SsrPostMeta | undefined = pid.length > 0 && ssrMetaByPostId.has(pid)
        ? ssrMetaByPostId.get(pid)
        : (i < ssrMetaList.length ? ssrMetaList[i] : undefined);
      const parsed: PostFloor | null = ThreadDetailParser.parsePostObject(item, fallbackFloor, meta);
      if (parsed !== null) {
        out.push(parsed);
      }
    }
    return out;
  }

  private static parseNuxtSinglePost(
    root: NuxtValue,
    ssrMetaByPostId: Map<string, SsrPostMeta>,
    fallbackMeta: SsrPostMeta | undefined
  ): PostFloor | null {
    const postNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'post');
    if (postNode === null || postNode.kind !== 'object') {
      return null;
    }
    const pid: string = firstNonEmpty(
      postNode.get('id')?.asString() ?? '',
      postNode.get('postId')?.asString() ?? ''
    ).trim();
    const meta: SsrPostMeta | undefined = pid.length > 0 && ssrMetaByPostId.has(pid)
      ? ssrMetaByPostId.get(pid)
      : fallbackMeta;
    return ThreadDetailParser.parsePostObject(postNode, 0, meta);
  }

  private static buildFloorsFromSsr(ssrMetaList: SsrPostMeta[], currentPage: number): PostFloor[] {
    const out: PostFloor[] = [];
    for (let i = 0; i < ssrMetaList.length; i++) {
      const m: SsrPostMeta = ssrMetaList[i];
      if (m.bodyText.length === 0 && m.imageUrls.length === 0) {
        continue;
      }
      out.push({
        postId: firstNonEmpty(m.postId, `${i + 1}`),
        floorNumber: currentPage <= 1 ? i : (currentPage - 1) * 20 + i,
        author: m.author,
        avatarUrl: m.avatarUrl,
        isOp: m.isOp,
        timestamp: '',
        ipRegion: '',
        bodyText: m.bodyText,
        quotedText: '',
        parentPostId: '',
        rootPostId: '',
        likes: 0,
        dislikes: 0,
        imageUrls: m.imageUrls,
        attachments: []
      });
    }
    return out;
  }
}
