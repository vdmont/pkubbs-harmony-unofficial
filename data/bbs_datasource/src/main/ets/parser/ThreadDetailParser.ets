import { PostAttachment, PostFloor, SafeLogger, ThreadDetailPage } from '@pkubbs/common_core';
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

function isUsableContentImageUrl(rawUrl: string): boolean {
  const trimmed: string = rawUrl.trim();
  if (trimmed.length === 0) {
    return false;
  }
  const lower: string = trimmed.toLowerCase();
  if (lower.startsWith('data:image/') || lower.startsWith('javascript:') ||
    lower.includes('/_nuxt/') || lower.includes('/static/icon') ||
    lower.endsWith('.svg') || lower.includes('avatar-frame')) {
    return false;
  }
  return lower.startsWith('/') || lower.startsWith('https://') || lower.startsWith('http://');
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
        if (isUsableContentImageUrl(u)) {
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
        return cleaned;
      }
    } else if (q.kind === 'object') {
      const rawHtml: string = firstNonEmpty(
        q.get('html')?.asString() ?? '',
        firstNonEmpty(q.get('content')?.asString() ?? '', q.get('text')?.asString() ?? '')
      );
      const author: string = firstNonEmpty(
        q.get('author')?.asString() ?? '',
        firstNonEmpty(q.get('nickname')?.asString() ?? '', q.get('username')?.asString() ?? '')
      ).trim();
      const cleaned: string = HtmlEntityUtil.htmlToReadableText(rawHtml);
      if (cleaned.length > 0) {
        return author.length > 0 ? `${author}: ${cleaned}` : cleaned;
      }
    }
  }
  return '';
}

function extractBodyText(post: NuxtValue): string {
  const rawHtml: string = post.get('html')?.asString() ?? '';
  if (rawHtml.length > 0) {
    const fromHtml: string = HtmlEntityUtil.htmlToReadableText(rawHtml);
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
    const card: string = chunks[i];
    const idMatch: RegExpExecArray | null = POST_ID_ANCHOR_REGEX.exec(card);
    const userMatch: RegExpExecArray | null = USERNAME_REGEX.exec(card);
    const contentMatch: RegExpExecArray | null = RICH_CONTENT_REGEX.exec(card);
    const isOp: boolean = card.includes('class="lz-tag"');
    const postId: string = idMatch !== null ? idMatch[1] : '';
    const author: string = userMatch !== null ? HtmlEntityUtil.stripHtmlTags(userMatch[1]) : '';
    const avatarUrl: string = extractAvatarFromHtml(card);
    const bodyHtml: string = contentMatch !== null ? contentMatch[1] : '';
    const bodyText: string = HtmlEntityUtil.htmlToReadableText(bodyHtml);
    // Scan the whole card (excluding nav/portrait) so attachments rendered outside .bbs-rich-content are caught too!
    const imageUrls: string[] = extractContentImagesFromHtml(card);
    list.push({
      postId: postId,
      author: author,
      avatarUrl: avatarUrl,
      isOp: isOp,
      bodyText: bodyText,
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
      fetchedAt: Date.now()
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
    const rawBody: string = extractBodyText(post);
    const bodyText: string = firstNonEmpty(rawBody, ssrMeta !== undefined ? ssrMeta.bodyText : '');
    const quotedText: string = extractQuoteText(post);

    const parentPostId: string = firstNonEmpty(
      post.get('parentPostId')?.asString() ?? '',
      firstNonEmpty(post.get('replyToPostId')?.asString() ?? '', post.get('quotePostId')?.asString() ?? '')
    ).trim();
    const rootPostId: string = (post.get('rootPostId')?.asString() ?? '').trim();

    const media: ParsedMediaBundle = ThreadDetailParser.buildMediaBundle(post, ssrMeta);

    if (bodyText.length === 0 && media.imageUrls.length === 0 && media.attachments.length === 0 && postId.length === 0) {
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
      attachments: media.attachments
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
