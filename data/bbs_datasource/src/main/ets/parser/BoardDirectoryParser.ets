import { BoardDirectoryData, BoardInfo, BoardZone } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const BOARD_BLOCK_SPLIT_REGEX: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\bboard-block\b[^"']*["'][^>]*>/i;
const SECTION_HREF_REGEX: RegExp = /href\s*=\s*["']\/boards\?section=([^"'&#]+)["']/i;
const ZONE_NAME_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\bname\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;
const BOARD_LINK_REGEX: RegExp = /<a\b[^>]*href\s*=\s*["']\/boards\/([^"'?#\/]+)["'][^>]*>([\s\S]*?)<\/a>/gi;

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function isValidBoardSlug(slug: string): boolean {
  const lower: string = slug.toLowerCase();
  return slug.length > 0 && lower !== 'new' && lower !== 'highlights';
}

function safeDecodeComponent(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch (_err) {
    return value;
  }
}

export class BoardDirectoryParser {
  static parse(html: string, sectionFilter: string): BoardDirectoryData {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const ssrZones: BoardZone[] = BoardDirectoryParser.parseSsrZones(html);
    const nuxtZones: BoardZone[] = BoardDirectoryParser.parseNuxtZones(nuxtRoot);
    const nuxtBoards: BoardInfo[] = BoardDirectoryParser.parseNuxtBoards(nuxtRoot, sectionFilter);

    const rawZones: BoardZone[] = nuxtZones.length >= ssrZones.length && nuxtZones.length > 0 ? nuxtZones : ssrZones;
    const ssrSectionByName: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < ssrZones.length; i++) {
      const sz: BoardZone = ssrZones[i];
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
        boardMap.set(key, b);
      } else {
        boardMap.set(key, {
          id: firstNonEmpty(existing.id, b.id),
          slug: existing.slug,
          name: firstNonEmpty(b.name, existing.name),
          zoneId: firstNonEmpty(existing.zoneId, b.zoneId),
          zoneName: firstNonEmpty(existing.zoneName, b.zoneName),
          description: firstNonEmpty(b.description, existing.description)
        });
      }
    };

    for (let i = 0; i < zones.length; i++) {
      const f: BoardInfo[] = zones[i].featuredBoards;
      for (let j = 0; j < f.length; j++) {
        registerBoard(f[j]);
      }
    }
    for (let i = 0; i < nuxtBoards.length; i++) {
      registerBoard(nuxtBoards[i]);
    }
    // Fallback: extract direct /boards/<slug> links from HTML if filtered section page used different block markup
    if (sectionFilter.length > 0 || boardMap.size === 0) {
      BOARD_LINK_REGEX.lastIndex = 0;
      let m: RegExpExecArray | null = BOARD_LINK_REGEX.exec(html);
      while (m !== null) {
        const slug: string = safeDecodeComponent(m[1].trim());
        const name: string = HtmlEntityUtil.stripHtmlTags(m[2]);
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
    boardMap.forEach((b: BoardInfo) => {
      allBoards.push(b);
    });

    return {
      sectionFilter: sectionFilter,
      zones: zones,
      boards: allBoards,
      fetchedAt: Date.now()
    };
  }

  private static parseSsrZones(html: string): BoardZone[] {
    const startIdx: number = html.indexOf('id="boards-list"');
    const slice: string = startIdx >= 0 ? html.substring(startIdx) : html;
    const chunks: string[] = slice.split(BOARD_BLOCK_SPLIT_REGEX);
    if (chunks.length <= 1) {
      return [];
    }
    const zones: BoardZone[] = [];
    for (let i = 1; i < chunks.length; i++) {
      const block: string = chunks[i];
      const secMatch: RegExpExecArray | null = SECTION_HREF_REGEX.exec(block);
      const nameMatch: RegExpExecArray | null = ZONE_NAME_REGEX.exec(block);
      if (secMatch === null && nameMatch === null) {
        continue;
      }
      const sectionParam: string = secMatch !== null ? safeDecodeComponent(secMatch[1].trim()) : `${i}`;
      const zoneName: string = nameMatch !== null ? HtmlEntityUtil.stripHtmlTags(nameMatch[1]) : sectionParam;

      const featured: BoardInfo[] = [];
      const seenSlugs: Set<string> = new Set<string>();
      const searchEnd: number = block.indexOf('</section>') >= 0 ? block.indexOf('</section>') : Math.min(block.length, 2500);
      const scoped: string = block.substring(0, searchEnd);
      BOARD_LINK_REGEX.lastIndex = 0;
      let linkMatch: RegExpExecArray | null = BOARD_LINK_REGEX.exec(scoped);
      while (linkMatch !== null) {
        const slug: string = safeDecodeComponent(linkMatch[1].trim());
        const bName: string = HtmlEntityUtil.stripHtmlTags(linkMatch[2]);
        const key: string = slug.toLowerCase();
        if (isValidBoardSlug(slug) && !seenSlugs.has(key)) {
          seenSlugs.add(key);
          featured.push({
            id: slug,
            slug: slug,
            name: firstNonEmpty(bName, slug),
            zoneId: sectionParam,
            zoneName: zoneName,
            description: ''
          });
        }
        linkMatch = BOARD_LINK_REGEX.exec(scoped);
      }

      if (zoneName.length > 0) {
        zones.push({
          id: sectionParam,
          sectionParam: sectionParam,
          name: zoneName,
          featuredBoards: featured
        });
      }
    }
    return zones;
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
      const hotArr: NuxtValue[] = (s.get('hot')?.asArray() ?? []).concat(s.get('boards')?.asArray() ?? []);
      const seen: Set<string> = new Set<string>();
      for (let j = 0; j < hotArr.length; j++) {
        const b: NuxtValue = hotArr[j];
        if (b.kind !== 'object') {
          continue;
        }
        const slug: string = firstNonEmpty(
          b.get('slug')?.asString() ?? '',
          b.get('engName')?.asString() ?? ''
        ).trim();
        const key: string = slug.toLowerCase();
        if (isValidBoardSlug(slug) && !seen.has(key)) {
          seen.add(key);
          featured.push({
            id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
            slug: slug,
            name: HtmlEntityUtil.decodeHtmlEntities(firstNonEmpty(b.get('name')?.asString() ?? '', slug)),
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

  private static parseNuxtBoards(root: NuxtValue, sectionFilter: string): BoardInfo[] {
    const out: BoardInfo[] = [];
    const groupsNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'groups');
    if (groupsNode !== null && groupsNode.kind === 'array') {
      const groups: NuxtValue[] = groupsNode.asArray();
      for (let i = 0; i < groups.length; i++) {
        const g: NuxtValue = groups[i];
        if (g.kind !== 'object') {
          continue;
        }
        const gName: string = HtmlEntityUtil.decodeHtmlEntities(g.get('name')?.asString() ?? '');
        const bList: NuxtValue[] = g.get('boards')?.asArray() ?? [];
        for (let j = 0; j < bList.length; j++) {
          const b: NuxtValue = bList[j];
          const slug: string = firstNonEmpty(
            b.get('slug')?.asString() ?? '',
            b.get('engName')?.asString() ?? ''
          ).trim();
          if (isValidBoardSlug(slug)) {
            out.push({
              id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
              slug: slug,
              name: HtmlEntityUtil.decodeHtmlEntities(firstNonEmpty(b.get('name')?.asString() ?? '', slug)),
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
        const slug: string = firstNonEmpty(
          b.get('slug')?.asString() ?? '',
          b.get('engName')?.asString() ?? ''
        ).trim();
        if (isValidBoardSlug(slug)) {
          out.push({
            id: firstNonEmpty(b.get('id')?.asString() ?? '', slug),
            slug: slug,
            name: HtmlEntityUtil.decodeHtmlEntities(firstNonEmpty(b.get('name')?.asString() ?? '', slug)),
            zoneId: sectionFilter,
            zoneName: '',
            description: HtmlEntityUtil.decodeHtmlEntities(b.get('description')?.asString() ?? '')
          });
        }
      }
    }
    return out;
  }
}
