import { BoardDirectoryData, BoardInfo, BoardZone, SafeLogger } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const BOARD_BLOCK_SPLIT_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bboard-block\b[^"']*["'][^>]*>/i;
const SECTION_HREF_REGEX: RegExp = /href\s*=\s*["']\/boards\?section=([^"'&#]+)["']/i;
const BLOCK_NAME_CLASS_REGEX: RegExp = /<(?:span|div|p)\b[^>]*class\s*=\s*["'][^"']*\bname\b[^"']*["'][^>]*>([\s\S]*?)<\/(?:span|div|p)>/i;
const BLOCK_HEADING_REGEX: RegExp = /<h[34]\b[^>]*>([\s\S]*?)<\/h[34]>/i;
const BOARD_LINK_REGEX: RegExp = /<a\b[^>]*href\s*=\s*["']\/boards\/([^"'?#\/]+)["'][^>]*>([\s\S]*?)<\/a>/gi;

interface SsrBoardLink {
  slug: string;
  text: string;
}

interface SsrDirectoryResult {
  zones: BoardZone[];
  boards: BoardInfo[];
}

interface NuxtBoardsResult {
  boards: BoardInfo[];
  sampleKeys: string[];
}

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function isValidBoardSlug(slug: string): boolean {
  const lower: string = slug.toLowerCase();
  return slug.length > 0 && lower !== 'new' && lower !== 'highlights';
}

function isSlugOnlyName(name: string, slug: string): boolean {
  const trimmedName: string = name.trim();
  if (trimmedName.length === 0) {
    return true;
  }
  return trimmedName.toLowerCase() === slug.trim().toLowerCase();
}

function pickBetterBoardName(existingName: string, incomingName: string, slug: string): string {
  const ex: string = existingName.trim();
  const inc: string = incomingName.trim();
  const exIsSlug: boolean = isSlugOnlyName(ex, slug);
  const incIsSlug: boolean = isSlugOnlyName(inc, slug);
  if (!exIsSlug) {
    return ex;
  }
  if (!incIsSlug) {
    return inc;
  }
  if (ex.length > 0) {
    return ex;
  }
  if (inc.length > 0) {
    return inc;
  }
  return slug;
}

function extractBoardSlug(b: NuxtValue): string {
  const keys: string[] = ['slug', 'engName', 'boardSlug', 'code'];
  for (let i = 0; i < keys.length; i++) {
    const val: string = (b.get(keys[i])?.asString() ?? '').trim();
    if (val.length > 0) {
      return val;
    }
  }
  return '';
}

function extractBoardDisplayName(b: NuxtValue, slug: string): string {
  const keys: string[] = ['name', 'boardName', 'title', 'zhName', 'cnName', 'cname', 'displayName'];
  let firstAny: string = '';
  for (let i = 0; i < keys.length; i++) {
    const raw: string = b.get(keys[i])?.asString() ?? '';
    if (raw.length === 0) {
      continue;
    }
    const decoded: string = HtmlEntityUtil.decodeHtmlEntities(raw).trim();
    if (decoded.length === 0) {
      continue;
    }
    if (firstAny.length === 0) {
      firstAny = decoded;
    }
    if (!isSlugOnlyName(decoded, slug)) {
      return decoded;
    }
  }
  return firstNonEmpty(firstAny, slug);
}

function extractBlockName(block: string): string {
  const m1: RegExpExecArray | null = BLOCK_NAME_CLASS_REGEX.exec(block);
  if (m1 !== null) {
    const text1: string = HtmlEntityUtil.stripHtmlTags(m1[1]).trim();
    if (text1.length > 0) {
      return text1;
    }
  }
  const m2: RegExpExecArray | null = BLOCK_HEADING_REGEX.exec(block);
  if (m2 !== null) {
    const text2: string = HtmlEntityUtil.stripHtmlTags(m2[1]).trim();
    if (text2.length > 0) {
      return text2;
    }
  }
  return '';
}

function trimBoardBlockTail(block: string): string {
  const lower: string = block.toLowerCase();
  const markers: string[] = ['</section>', '</main>', '<footer', '<script', 'id="__nuxt_data__"'];
  let cutoff: number = block.length;
  for (let i = 0; i < markers.length; i++) {
    const idx: number = lower.indexOf(markers[i]);
    if (idx >= 0 && idx < cutoff) {
      cutoff = idx;
    }
  }
  return cutoff < block.length ? block.substring(0, cutoff) : block;
}

function safeDecodeComponent(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch (_err) {
    return value;
  }
}

export function mergeBoardListsNonClobbering(base: BoardInfo[], incoming: BoardInfo[]): BoardInfo[] {
  const map: Map<string, BoardInfo> = new Map<string, BoardInfo>();
  const add = (b: BoardInfo): void => {
    if (!isValidBoardSlug(b.slug)) {
      return;
    }
    const key: string = b.slug.toLowerCase();
    const existing: BoardInfo | undefined = map.get(key);
    if (existing === undefined) {
      map.set(key, {
        id: firstNonEmpty(b.id, b.slug),
        slug: b.slug,
        name: pickBetterBoardName('', b.name, b.slug),
        zoneId: b.zoneId,
        zoneName: b.zoneName,
        description: b.description
      });
    } else {
      map.set(key, {
        id: firstNonEmpty(existing.id, b.id),
        slug: existing.slug,
        name: pickBetterBoardName(existing.name, b.name, existing.slug),
        zoneId: firstNonEmpty(existing.zoneId, b.zoneId),
        zoneName: firstNonEmpty(existing.zoneName, b.zoneName),
        description: firstNonEmpty(b.description, existing.description)
      });
    }
  };
  for (let i = 0; i < base.length; i++) {
    add(base[i]);
  }
  for (let i = 0; i < incoming.length; i++) {
    add(incoming[i]);
  }
  const out: BoardInfo[] = [];
  map.forEach((b: BoardInfo) => {
    out.push(b);
  });
  return out;
}

export class BoardDirectoryParser {
  static parse(html: string, sectionFilter: string): BoardDirectoryData {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const ssrDir: SsrDirectoryResult = BoardDirectoryParser.parseSsrDirectory(html, sectionFilter);
    const nuxtZones: BoardZone[] = BoardDirectoryParser.parseNuxtZones(nuxtRoot);
    const nuxtBoardsRes: NuxtBoardsResult = BoardDirectoryParser.parseNuxtBoards(nuxtRoot, sectionFilter);

    const rawZones: BoardZone[] = nuxtZones.length >= ssrDir.zones.length && nuxtZones.length > 0
      ? nuxtZones
      : ssrDir.zones;
    const ssrSectionByName: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < ssrDir.zones.length; i++) {
      const sz: BoardZone = ssrDir.zones[i];
      if (sz.name.length > 0 && sz.sectionParam.length > 0) {
        ssrSectionByName.set(sz.name.trim(), sz.sectionParam);
      }
    }
    const zones: BoardZone[] = [];
    for (let i = 0; i < rawZones.length; i++) {
      const z: BoardZone = rawZones[i];
      const verifiedParam: string | undefined = ssrSectionByName.get(z.name.trim());
      if (verifiedParam !== undefined && verifiedParam.length > 0 && verifiedParam !== z.sectionParam) {
        zones.push({
          id: z.id,
          sectionParam: verifiedParam,
          name: z.name,
          featuredBoards: z.featuredBoards
        });
      } else {
        zones.push(z);
      }
    }
    const boardMap: Map<string, BoardInfo> = new Map<string, BoardInfo>();

    const registerBoard = (b: BoardInfo): void => {
      if (!isValidBoardSlug(b.slug)) {
        return;
      }
      const key: string = b.slug.toLowerCase();
      const existing: BoardInfo | undefined = boardMap.get(key);
      if (existing === undefined) {
        boardMap.set(key, {
          id: firstNonEmpty(b.id, b.slug),
          slug: b.slug,
          name: pickBetterBoardName('', b.name, b.slug),
          zoneId: b.zoneId,
          zoneName: b.zoneName,
          description: b.description
        });
      } else {
        boardMap.set(key, {
          id: firstNonEmpty(existing.id, b.id),
          slug: existing.slug,
          name: pickBetterBoardName(existing.name, b.name, existing.slug),
          zoneId: firstNonEmpty(existing.zoneId, b.zoneId),
          zoneName: firstNonEmpty(existing.zoneName, b.zoneName),
          description: firstNonEmpty(b.description, existing.description)
        });
      }
    };

    for (let i = 0; i < nuxtBoardsRes.boards.length; i++) {
      registerBoard(nuxtBoardsRes.boards[i]);
    }
    for (let i = 0; i < ssrDir.boards.length; i++) {
      registerBoard(ssrDir.boards[i]);
    }
    for (let i = 0; i < zones.length; i++) {
      const f: BoardInfo[] = zones[i].featuredBoards;
      for (let j = 0; j < f.length; j++) {
        registerBoard(f[j]);
      }
    }
    // Fallback: extract direct /boards/<slug> links without overwriting real Chinese names
    if (sectionFilter.length > 0 || boardMap.size === 0) {
      BOARD_LINK_REGEX.lastIndex = 0;
      let m: RegExpExecArray | null = BOARD_LINK_REGEX.exec(html);
      while (m !== null) {
        const slug: string = safeDecodeComponent(m[1].trim());
        const name: string = HtmlEntityUtil.stripHtmlTags(m[2]).trim();
        if (isValidBoardSlug(slug) && name.length > 0) {
          registerBoard({
            id: slug,
            slug: slug,
            name: name,
            zoneId: sectionFilter,
            zoneName: '',
            description: ''
          });
        }
        m = BOARD_LINK_REGEX.exec(html);
      }
    }

    const allBoards: BoardInfo[] = [];
    let namedCount: number = 0;
    boardMap.forEach((b: BoardInfo) => {
      if (!isSlugOnlyName(b.name, b.slug)) {
        namedCount++;
      }
      allBoards.push(b);
    });

    SafeLogger.info(
      `[DATA] Boards meta: section=${sectionFilter || 'all'} nuxtBoards=${nuxtBoardsRes.boards.length} ` +
      `ssrBoards=${ssrDir.boards.length} total=${allBoards.length} named=${namedCount} ` +
      `sampleKeys=[${nuxtBoardsRes.sampleKeys.join(',')}]`
    );

    return {
      sectionFilter: sectionFilter,
      zones: zones,
      boards: allBoards,
      fetchedAt: Date.now()
    };
  }

  private static parseSsrDirectory(html: string, sectionFilter: string): SsrDirectoryResult {
    const startIdx: number = html.indexOf('id="boards-list"');
    const slice: string = startIdx >= 0 ? html.substring(startIdx) : html;
    const chunks: string[] = slice.split(BOARD_BLOCK_SPLIT_REGEX);
    if (chunks.length <= 1) {
      return { zones: [], boards: [] };
    }
    const zones: BoardZone[] = [];
    const boards: BoardInfo[] = [];
    for (let i = 1; i < chunks.length; i++) {
      const scoped: string = trimBoardBlockTail(chunks[i]);
      const secMatch: RegExpExecArray | null = SECTION_HREF_REGEX.exec(scoped);
      const blockName: string = extractBlockName(scoped);

      const links: SsrBoardLink[] = [];
      const seenSlugs: Set<string> = new Set<string>();
      BOARD_LINK_REGEX.lastIndex = 0;
      let linkMatch: RegExpExecArray | null = BOARD_LINK_REGEX.exec(scoped);
      while (linkMatch !== null) {
        const slug: string = safeDecodeComponent(linkMatch[1].trim());
        const bText: string = HtmlEntityUtil.stripHtmlTags(linkMatch[2]).trim();
        const key: string = slug.toLowerCase();
        if (isValidBoardSlug(slug) && !seenSlugs.has(key)) {
          seenSlugs.add(key);
          links.push({ slug: slug, text: bText });
        }
        linkMatch = BOARD_LINK_REGEX.exec(scoped);
      }

      if (secMatch !== null) {
        const sectionParam: string = safeDecodeComponent(secMatch[1].trim());
        const zoneName: string = firstNonEmpty(blockName, sectionParam);
        const featured: BoardInfo[] = [];
        for (let j = 0; j < links.length; j++) {
          const lnk: SsrBoardLink = links[j];
          featured.push({
            id: lnk.slug,
            slug: lnk.slug,
            name: pickBetterBoardName(lnk.text, '', lnk.slug),
            zoneId: sectionParam,
            zoneName: zoneName,
            description: ''
          });
        }
        if (zoneName.length > 0) {
          zones.push({
            id: sectionParam,
            sectionParam: sectionParam,
            name: zoneName,
            featuredBoards: featured
          });
        }
      } else if (links.length === 1) {
        const single: SsrBoardLink = links[0];
        boards.push({
          id: single.slug,
          slug: single.slug,
          name: pickBetterBoardName(blockName, single.text, single.slug),
          zoneId: sectionFilter,
          zoneName: sectionFilter,
          description: ''
        });
      } else if (links.length > 1) {
        for (let j = 0; j < links.length; j++) {
          const lnk: SsrBoardLink = links[j];
          boards.push({
            id: lnk.slug,
            slug: lnk.slug,
            name: pickBetterBoardName(lnk.text, '', lnk.slug),
            zoneId: sectionFilter,
            zoneName: blockName,
            description: ''
          });
        }
      }
    }
    return { zones: zones, boards: boards };
  }

  private static parseNuxtZones(root: NuxtValue): BoardZone[] {
    const sectionsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'sections');
    if (sectionsNode === null || sectionsNode.kind !== 'array') {
      return [];
    }
    const items: NuxtValue[] = sectionsNode.asArray();
    const out: BoardZone[] = [];
    for (let i = 0; i < items.length; i++) {
      const s: NuxtValue = items[i];
      if (s.kind !== 'object') {
        continue;
      }
      const slugOrEng: string = firstNonEmpty(
        s.get('slug')?.asString() ?? '',
        s.get('engName')?.asString() ?? ''
      ).trim();
      const rawId: string = (s.get('id')?.asString() ?? '').trim();
      const id: string = firstNonEmpty(slugOrEng, rawId);
      const name: string = HtmlEntityUtil.decodeHtmlEntities(
        firstNonEmpty(s.get('name')?.asString() ?? '', id)
      ).trim();
      if (id.length === 0 || name.length === 0) {
        continue;
      }
      const featured: BoardInfo[] = [];
      const childBoards: NuxtValue[] = (s.get('children')?.asArray() ?? []).concat(s.get('subBoards')?.asArray() ?? []);
      const hotArr: NuxtValue[] = (s.get('hot')?.asArray() ?? [])
        .concat(s.get('boards')?.asArray() ?? [])
        .concat(childBoards);
      const seen: Set<string> = new Set<string>();
      for (let j = 0; j < hotArr.length; j++) {
        const b: NuxtValue = hotArr[j];
        if (b.kind !== 'object') {
          continue;
        }
        const slug: string = extractBoardSlug(b);
        const key: string = slug.toLowerCase();
        if (isValidBoardSlug(slug) && !seen.has(key)) {
          seen.add(key);
          featured.push({
            id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
            slug: slug,
            name: extractBoardDisplayName(b, slug),
            zoneId: id,
            zoneName: name,
            description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
          });
        }
      }
      out.push({
        id: id,
        sectionParam: id,
        name: name,
        featuredBoards: featured
      });
    }
    return out;
  }

  private static parseNuxtBoards(root: NuxtValue, sectionFilter: string): NuxtBoardsResult {
    const out: BoardInfo[] = [];
    let sampleKeys: string[] = [];
    const captureKeys = (b: NuxtValue): void => {
      if (sampleKeys.length === 0 && b.kind === 'object') {
        sampleKeys = b.keys().slice(0, 12);
      }
    };

    const groupsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'groups');
    if (groupsNode !== null && groupsNode.kind === 'array') {
      const groups: NuxtValue[] = groupsNode.asArray();
      for (let i = 0; i < groups.length; i++) {
        const g: NuxtValue = groups[i];
        if (g.kind !== 'object') {
          continue;
        }
        const gName: string = HtmlEntityUtil.decodeHtmlEntities(g.get('name')?.asString() ?? '');
        const bList: NuxtValue[] = (g.get('boards')?.asArray() ?? [])
          .concat(g.get('children')?.asArray() ?? [])
          .concat(g.get('subBoards')?.asArray() ?? []);
        for (let j = 0; j < bList.length; j++) {
          const b: NuxtValue = bList[j];
          if (b.kind !== 'object') {
            continue;
          }
          const slug: string = extractBoardSlug(b);
          if (isValidBoardSlug(slug)) {
            captureKeys(b);
            out.push({
              id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
              slug: slug,
              name: extractBoardDisplayName(b, slug),
              zoneId: sectionFilter,
              zoneName: gName,
              description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
            });
          }
        }
      }
    }
    const boardsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'boards');
    if (boardsNode !== null && boardsNode.kind === 'array') {
      const bArr: NuxtValue[] = boardsNode.asArray();
      for (let i = 0; i < bArr.length; i++) {
        const b: NuxtValue = bArr[i];
        if (b.kind !== 'object') {
          continue;
        }
        const slug: string = extractBoardSlug(b);
        if (isValidBoardSlug(slug)) {
          captureKeys(b);
          out.push({
            id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
            slug: slug,
            name: extractBoardDisplayName(b, slug),
            zoneId: sectionFilter,
            zoneName: '',
            description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
          });
        }
      }
    }
    if (sectionFilter.length > 0 && out.length === 0) {
      const itemsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'items');
      if (itemsNode !== null && itemsNode.kind === 'array') {
        const itemsArr: NuxtValue[] = itemsNode.asArray();
        for (let i = 0; i < itemsArr.length; i++) {
          const b: NuxtValue = itemsArr[i];
          if (b.kind !== 'object') {
            continue;
          }
          const slug: string = extractBoardSlug(b);
          if (isValidBoardSlug(slug)) {
            captureKeys(b);
            out.push({
              id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
              slug: slug,
              name: extractBoardDisplayName(b, slug),
              zoneId: sectionFilter,
              zoneName: '',
              description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
            });
          }
        }
      }
    }
    return { boards: out, sampleKeys: sampleKeys };
  }
}
