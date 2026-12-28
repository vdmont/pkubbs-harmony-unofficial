import { HtmlEntityUtil } from './HtmlEntityUtil';
import { InlineStyleSpan, PreviewBlock } from './MarkdownToBbsHtml';

const SAFE_HEX_COLOR_RE: RegExp = /^#[0-9a-fA-F]{6}$/;
const SAFE_LINK_HREF_RE: RegExp = /^(https?:\/\/|\/)/i;
const SAFE_CODE_LANG_RE: RegExp = /^[a-zA-Z0-9_+-]{1,30}$/;
const READING_QUOTE_DIV_RE: RegExp = /<div\b[^>]*class\s*=\s*["'][^"']*\breading-quote\b[^"']*["'][^>]*>[\s\S]*?<\/div>/gi;
const QUOTEHEAD_P_RE: RegExp = /<p\b[^>]*class\s*=\s*["'][^"']*\bquotehead\b[^"']*["'][^>]*>[\s\S]*?<\/p>/gi;
const BLOCKQUOTE_P_RE: RegExp = /<p\b[^>]*class\s*=\s*["'][^"']*\bblockquote\b[^"']*["'][^>]*>[\s\S]*?<\/p>/gi;
const QUOTE_MARKER_START_RE: RegExp = /^\s*(?:\u3010\s*\u5728\s+.+?\s*\u7684(?:\u5927\u4f5c|\u5e16\u5b50)\u4e2d\u63d0\u5230\s*[:\uff1a]\s*\u3011|.+?\s*\u5728\s*.+?\s*\u7684(?:\u5e16\u5b50|\u5927\u4f5c)\u4e2d\u63d0\u5230\s*[:\uff1a])/i;
const ANNOTATION_TEX_RE: RegExp = /<annotation\b[^>]*encoding\s*=\s*["']application\/x-tex["'][^>]*>([\s\S]*?)<\/annotation>/i;
const COLOR_STYLE_RE: RegExp = /(?:^|;)\s*color\s*:\s*(#[0-9a-fA-F]{6}|rgb\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*\))/i;
const BG_COLOR_STYLE_RE: RegExp = /(?:^|;)\s*background-color\s*:\s*(#[0-9a-fA-F]{6}|rgb\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*\))/i;
const HREF_ATTR_RE: RegExp = /\bhref\s*=\s*["']([^"']+)["']/i;
const STYLE_ATTR_RE: RegExp = /\bstyle\s*=\s*["']([^"']+)["']/i;
const DATA_MATH_ATTR_RE: RegExp = /\bdata-math\s*=\s*["']([^"']+)["']/i;
const CODE_LANG_ATTR_RE: RegExp = /\bclass\s*=\s*["'][^"']*\blanguage-([a-zA-Z0-9_+-]{1,30})\b[^"']*["']/i;
const SRC_ATTR_RE: RegExp = /\bsrc\s*=\s*["']([^"']+)["']/i;
const ALT_ATTR_RE: RegExp = /\balt\s*=\s*["']([^"']*)["']/i;

interface ActiveStyle {
  bold: boolean;
  italic: boolean;
  underline: boolean;
  strike: boolean;
  code: boolean;
  math: boolean;
  color: string;
  bgColor: string;
  linkUrl: string;
}

function emptyStyle(): ActiveStyle {
  return {
    bold: false,
    italic: false,
    underline: false,
    strike: false,
    code: false,
    math: false,
    color: '',
    bgColor: '',
    linkUrl: ''
  };
}

function copyStyle(s: ActiveStyle): ActiveStyle {
  return {
    bold: s.bold,
    italic: s.italic,
    underline: s.underline,
    strike: s.strike,
    code: s.code,
    math: s.math,
    color: s.color,
    bgColor: s.bgColor,
    linkUrl: s.linkUrl
  };
}

function normalizeColorValue(raw: string): string {
  const trimmed: string = raw.trim().toLowerCase();
  if (SAFE_HEX_COLOR_RE.test(trimmed)) {
    return trimmed;
  }
  const m: RegExpExecArray | null = /^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$/i.exec(trimmed);
  if (m !== null) {
    const r: number = Math.min(255, Math.max(0, parseInt(m[1], 10)));
    const g: number = Math.min(255, Math.max(0, parseInt(m[2], 10)));
    const b: number = Math.min(255, Math.max(0, parseInt(m[3], 10)));
    const hr: string = r.toString(16).padStart(2, '0');
    const hg: string = g.toString(16).padStart(2, '0');
    const hb: string = b.toString(16).padStart(2, '0');
    return `#${hr}${hg}${hb}`;
  }
  return '';
}

function escapeXmlAttrText(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function findMatchingSpanClose(html: string, openTagEnd: number): number {
  let depth: number = 1;
  let pos: number = openTagEnd;
  while (pos < html.length && depth > 0) {
    const nextOpen: number = html.toLowerCase().indexOf('<span', pos);
    const nextClose: number = html.toLowerCase().indexOf('</span>', pos);
    if (nextClose < 0) {
      return -1;
    }
    if (nextOpen >= 0 && nextOpen < nextClose) {
      const charAfter: string = html.charAt(nextOpen + 5);
      if (charAfter === '>' || charAfter === ' ' || charAfter === '\t' || charAfter === '\n' || charAfter === '\r') {
        depth++;
      }
      pos = nextOpen + 5;
    } else {
      depth--;
      if (depth === 0) {
        return nextClose;
      }
      pos = nextClose + 7;
    }
  }
  return -1;
}

function findMatchingTagClose(html: string, tagName: string, openTagEnd: number): number {
  const lower: string = html.toLowerCase();
  const openToken: string = `<${tagName}`;
  const closeToken: string = `</${tagName}>`;
  let depth: number = 1;
  let pos: number = openTagEnd;
  while (pos < lower.length && depth > 0) {
    const nextOpen: number = lower.indexOf(openToken, pos);
    const nextClose: number = lower.indexOf(closeToken, pos);
    if (nextClose < 0) {
      return -1;
    }
    if (nextOpen >= 0 && nextOpen < nextClose) {
      const after: string = lower.charAt(nextOpen + openToken.length);
      if (after === '>' || after === ' ' || after === '\t' || after === '\n' || after === '\r' || after === '/') {
        depth++;
      }
      pos = nextOpen + openToken.length;
    } else {
      depth--;
      if (depth === 0) {
        return nextClose;
      }
      pos = nextClose + closeToken.length;
    }
  }
  return -1;
}

function appendSpan(out: InlineStyleSpan[], text: string, style: ActiveStyle): void {
  if (text.length === 0) {
    return;
  }
  out.push({
    text: text,
    bold: style.bold,
    italic: style.italic,
    underline: style.underline,
    strike: style.strike,
    code: style.code,
    math: style.math,
    color: style.color,
    bgColor: style.bgColor,
    linkUrl: style.linkUrl
  });
}

function parseInlineHtml(html: string, style: ActiveStyle, out: InlineStyleSpan[]): void {
  let pos: number = 0;
  let buf: string = '';

  const flush = (): void => {
    if (buf.length > 0) {
      appendSpan(out, HtmlEntityUtil.decodeHtmlEntities(buf), style);
      buf = '';
    }
  };

  while (pos < html.length) {
    const lt: number = html.indexOf('<', pos);
    if (lt < 0) {
      buf += html.substring(pos);
      break;
    }
    if (lt > pos) {
      buf += html.substring(pos, lt);
    }
    const gt: number = html.indexOf('>', lt + 1);
    if (gt < 0) {
      buf += html.substring(lt);
      break;
    }
    const rawTag: string = html.substring(lt + 1, gt).trim();
    if (rawTag.length === 0) {
      pos = gt + 1;
      continue;
    }
    if (rawTag.startsWith('!')) {
      pos = gt + 1;
      continue;
    }
    if (rawTag.startsWith('/')) {
      pos = gt + 1;
      continue;
    }

    const spaceIdx: number = rawTag.search(/\s|\//);
    const tagName: string = (spaceIdx >= 0 ? rawTag.substring(0, spaceIdx) : rawTag).toLowerCase();
    const attrs: string = spaceIdx >= 0 ? rawTag.substring(spaceIdx) : '';
    const selfClosing: boolean = rawTag.endsWith('/');

    if (tagName === 'br') {
      flush();
      appendSpan(out, '\n', style);
      pos = gt + 1;
      continue;
    }
    if (tagName === 'img') {
      pos = gt + 1;
      continue;
    }
    if (selfClosing) {
      pos = gt + 1;
      continue;
    }

    const closeIdx: number = findMatchingTagClose(html, tagName, gt + 1);
    if (closeIdx < 0) {
      pos = gt + 1;
      continue;
    }
    const inner: string = html.substring(gt + 1, closeIdx);
    const nextPos: number = closeIdx + tagName.length + 3;

    if (tagName === 'strong' || tagName === 'b') {
      flush();
      const s: ActiveStyle = copyStyle(style);
      s.bold = true;
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }
    if (tagName === 'em' || tagName === 'i') {
      flush();
      const s: ActiveStyle = copyStyle(style);
      s.italic = true;
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }
    if (tagName === 'u') {
      flush();
      const s: ActiveStyle = copyStyle(style);
      s.underline = true;
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }
    if (tagName === 's' || tagName === 'del' || tagName === 'strike') {
      flush();
      const s: ActiveStyle = copyStyle(style);
      s.strike = true;
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }
    if (tagName === 'code') {
      flush();
      const mathM: RegExpExecArray | null = DATA_MATH_ATTR_RE.exec(attrs);
      const mathKind: string = mathM !== null ? mathM[1].trim().toLowerCase() : '';
      const decodedInner: string = HtmlEntityUtil.decodeHtmlEntities(HtmlEntityUtil.stripHtmlTags(inner));
      if (mathKind === 'math' || mathKind === 'tex') {
        const s: ActiveStyle = copyStyle(style);
        s.math = true;
        appendSpan(out, decodedInner, s);
      } else {
        const s: ActiveStyle = copyStyle(style);
        s.code = true;
        appendSpan(out, decodedInner, s);
      }
      pos = nextPos;
      continue;
    }
    if (tagName === 'span') {
      flush();
      const classM: RegExpExecArray | null = /\bclass\s*=\s*["']([^"']*)["']/i.exec(attrs);
      const clsLower: string = classM !== null ? classM[1].toLowerCase() : '';
      const dataTypeM: RegExpExecArray | null = /\bdata-type\s*=\s*["']inline-math["']/i.exec(attrs);
      if (dataTypeM !== null) {
        const latexM: RegExpExecArray | null = /\bdata-latex\s*=\s*["']([^"']*)["']/i.exec(attrs);
        if (latexM !== null) {
          const s: ActiveStyle = copyStyle(style);
          s.math = true;
          appendSpan(out, HtmlEntityUtil.decodeHtmlEntities(latexM[1]), s);
          pos = nextPos;
          continue;
        }
      }
      if (/\bkatex(?:-display)?\b/.test(clsLower)) {
        out.push({
          text: '',
          bold: style.bold,
          italic: style.italic,
          underline: style.underline,
          strike: style.strike,
          code: false,
          math: true,
          color: style.color,
          bgColor: style.bgColor,
          linkUrl: style.linkUrl,
          mathHtml: html.substring(lt, nextPos)
        });
        pos = nextPos;
        continue;
      }
      const s: ActiveStyle = copyStyle(style);
      const styleM: RegExpExecArray | null = STYLE_ATTR_RE.exec(attrs);
      if (styleM !== null) {
        const styleVal: string = HtmlEntityUtil.decodeHtmlEntities(styleM[1]);
        const cM: RegExpExecArray | null = COLOR_STYLE_RE.exec(styleVal);
        if (cM !== null) {
          const norm: string = normalizeColorValue(cM[1]);
          if (norm.length > 0) {
            s.color = norm;
          }
        }
        const bgM: RegExpExecArray | null = BG_COLOR_STYLE_RE.exec(styleVal);
        if (bgM !== null) {
          const normBg: string = normalizeColorValue(bgM[1]);
          if (normBg.length > 0) {
            s.bgColor = normBg;
          }
        }
      }
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }
    if (tagName === 'a') {
      flush();
      const s: ActiveStyle = copyStyle(style);
      const hrefM: RegExpExecArray | null = HREF_ATTR_RE.exec(attrs);
      if (hrefM !== null) {
        const href: string = HtmlEntityUtil.decodeHtmlEntities(hrefM[1]).trim();
        if (SAFE_LINK_HREF_RE.test(href)) {
          s.linkUrl = href;
        }
      }
      parseInlineHtml(inner, s, out);
      pos = nextPos;
      continue;
    }

    parseInlineHtml(inner, style, out);
    pos = nextPos;
  }

  flush();
}

function splitParagraphSpansToLines(spans: InlineStyleSpan[]): InlineStyleSpan[][] {
  const lines: InlineStyleSpan[][] = [];
  let cur: InlineStyleSpan[] = [];
  for (let i = 0; i < spans.length; i++) {
    const sp: InlineStyleSpan = spans[i];
    if (!sp.text.includes('\n')) {
      cur.push(sp);
      continue;
    }
    const parts: string[] = sp.text.split('\n');
    for (let j = 0; j < parts.length; j++) {
      if (parts[j].length > 0) {
        cur.push({
          text: parts[j],
          bold: sp.bold,
          italic: sp.italic,
          underline: sp.underline,
          strike: sp.strike,
          code: sp.code,
          math: sp.math,
          color: sp.color,
          bgColor: sp.bgColor,
          linkUrl: sp.linkUrl
        });
      }
      if (j < parts.length - 1) {
        lines.push(cur);
        cur = [];
      }
    }
  }
  if (cur.length > 0) {
    lines.push(cur);
  }
  return lines;
}

function spanToMarkdown(span: InlineStyleSpan): string {
  if (span.math) {
    return `$${span.text}$`;
  }
  if (span.code) {
    return `\`${span.text}\``;
  }
  let out: string = span.text;
  if (span.color.length > 0 && SAFE_HEX_COLOR_RE.test(span.color)) {
    out = `[color=${span.color}]${out}[/color]`;
  }
  if (span.bgColor.length > 0 && SAFE_HEX_COLOR_RE.test(span.bgColor)) {
    out = `[bg=${span.bgColor}]${out}[/bg]`;
  }
  if (span.strike) {
    out = `~~${out}~~`;
  }
  if (span.underline) {
    out = `++${out}++`;
  }
  if (span.italic) {
    out = `*${out}*`;
  }
  if (span.bold) {
    out = `**${out}**`;
  }
  if (span.linkUrl.length > 0 && SAFE_LINK_HREF_RE.test(span.linkUrl)) {
    out = `[${out}](${span.linkUrl})`;
  }
  return out;
}

function spansToMarkdown(spans: InlineStyleSpan[]): string {
  const parts: string[] = [];
  for (let i = 0; i < spans.length; i++) {
    parts.push(spanToMarkdown(spans[i]));
  }
  return parts.join('');
}

function trimTrailingBlankBlocks(blocks: PreviewBlock[]): PreviewBlock[] {
  let end: number = blocks.length;
  while (end > 0 && blocks[end - 1].kind === 'blank') {
    end--;
  }
  return blocks.slice(0, end);
}

/**
 * Pure-ArkTS parser converting PKU BBS TipTap/KaTeX HTML into rich PreviewBlocks
 * (shared with RichBlocksView & KaTeXFormulaView) and back to editable Markdown.
 */
export class BbsHtmlToBlocks {
  /**
   * Replaces server-rendered KaTeX HTML spans with canonical `<code data-math="tex|math">`
   * tags using the embedded `<annotation encoding="application/x-tex">` source so formulas
   * render natively via offline KaTeX without duplicate fallback text.
   */
  static extractLatexFromKatexHtml(rawHtml: string): string {
    if (rawHtml.length === 0 || !rawHtml.includes('katex')) {
      return rawHtml;
    }
    let out: string = '';
    let pos: number = 0;
    const lower: string = rawHtml.toLowerCase();
    while (pos < rawHtml.length) {
      const idx: number = lower.indexOf('<span', pos);
      if (idx < 0) {
        out += rawHtml.substring(pos);
        break;
      }
      const gt: number = rawHtml.indexOf('>', idx + 5);
      if (gt < 0) {
        out += rawHtml.substring(pos);
        break;
      }
      const openAttrs: string = rawHtml.substring(idx + 5, gt).toLowerCase();
      const isDisplay: boolean = /\bclass\s*=\s*["'][^"']*\bkatex-display\b/.test(openAttrs);
      const isInline: boolean = !isDisplay && /\bclass\s*=\s*["'][^"']*\bkatex\b/.test(openAttrs);
      if (!isDisplay && !isInline) {
        out += rawHtml.substring(pos, gt + 1);
        pos = gt + 1;
        continue;
      }
      const closeIdx: number = findMatchingSpanClose(rawHtml, gt + 1);
      if (closeIdx < 0) {
        out += rawHtml.substring(pos, gt + 1);
        pos = gt + 1;
        continue;
      }
      const inner: string = rawHtml.substring(gt + 1, closeIdx);
      const texM: RegExpExecArray | null = ANNOTATION_TEX_RE.exec(inner);
      if (texM !== null) {
        const tex: string = HtmlEntityUtil.decodeHtmlEntities(texM[1]).trim();
        out += rawHtml.substring(pos, idx);
        if (isDisplay) {
          out += `<p><code data-math="tex">${escapeXmlAttrText(tex)}</code></p>`;
        } else {
          out += `<code data-math="math">${escapeXmlAttrText(tex)}</code>`;
        }
        pos = closeIdx + 7;
        continue;
      }
      out += rawHtml.substring(pos, gt + 1);
      pos = gt + 1;
    }
    return out;
  }

  /**
   * Strips auto-generated BBS reply-quote wrappers (`reading-quote`, `quotehead`,
   * `blockquote` class paragraphs, and trailing `XXX在XXX的帖子中提到:` blocks) while
   * keeping user-authored `<blockquote>` blocks intact.
   */
  static stripInlineQuoteFromHtml(rawHtml: string): string {
    if (rawHtml.length === 0) {
      return '';
    }
    let cleaned: string = rawHtml;
    READING_QUOTE_DIV_RE.lastIndex = 0;
    cleaned = cleaned.replace(READING_QUOTE_DIV_RE, '');
    QUOTEHEAD_P_RE.lastIndex = 0;
    cleaned = cleaned.replace(QUOTEHEAD_P_RE, '');
    BLOCKQUOTE_P_RE.lastIndex = 0;
    cleaned = cleaned.replace(BLOCKQUOTE_P_RE, '');

    // Remove trailing <p> quote marker ("XXX 在 XXX 的帖子中提到：") and any quoted <p> lines after it
    const pRe: RegExp = /<p\b[^>]*>([\s\S]*?)<\/p>/gi;
    let m: RegExpExecArray | null = pRe.exec(cleaned);
    let cutIndex: number = -1;
    while (m !== null) {
      const plain: string = HtmlEntityUtil.htmlToReadableText(m[1]).trim();
      if (QUOTE_MARKER_START_RE.test(plain)) {
        cutIndex = m.index;
        break;
      }
      m = pRe.exec(cleaned);
    }
    if (cutIndex >= 0) {
      cleaned = cleaned.substring(0, cutIndex);
    }
    return cleaned.trim();
  }

  static parseHtml(rawHtml: string): PreviewBlock[] {
    if (rawHtml.trim().length === 0) {
      return [];
    }
    const normalized: string = BbsHtmlToBlocks.extractLatexFromKatexHtml(rawHtml);
    const blocks: PreviewBlock[] = [];
    let pos: number = 0;

    const pushParagraphHtml = (frag: string): void => {
      const trimmed: string = frag.trim();
      if (trimmed.length === 0) {
        return;
      }
      const lowerFrag: string = trimmed.toLowerCase();
      if (lowerFrag === '<br>' || lowerFrag === '<br/>' || lowerFrag === '<br />') {
        blocks.push({
          kind: 'blank',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: ''
        });
        return;
      }
      // Single display TeX math block: <code data-math="tex">...</code>
      const displayMathM: RegExpExecArray | null = /^\s*<code\b[^>]*data-math\s*=\s*["']tex["'][^>]*>([\s\S]*?)<\/code>\s*$/i.exec(trimmed);
      if (displayMathM !== null) {
        const latex: string = HtmlEntityUtil.decodeHtmlEntities(HtmlEntityUtil.stripHtmlTags(displayMathM[1])).trim();
        if (latex.length > 0) {
          blocks.push({
            kind: 'math_block',
            spans: [],
            quoteLines: [],
            codeLang: '',
            rawText: latex,
            imageUrl: '',
            imageAlt: ''
          });
        }
        return;
      }
      // Single pre-rendered KaTeX display span (no <annotation>): <span class="katex-display">...</span>
      if (/^<span\b[^>]*class\s*=\s*["'][^"']*\bkatex-display\b[^"']*["'][^>]*>/i.test(trimmed) &&
        /<\/span>$/i.test(trimmed)) {
        blocks.push({
          kind: 'math_block',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: '',
          mathHtml: trimmed
        });
        return;
      }
      const spans: InlineStyleSpan[] = [];
      parseInlineHtml(trimmed, emptyStyle(), spans);
      if (spans.length === 0) {
        return;
      }
      let hasVisible: boolean = false;
      for (let i = 0; i < spans.length; i++) {
        if (spans[i].text.trim().length > 0 || (spans[i].mathHtml !== undefined && (spans[i].mathHtml as string).length > 0)) {
          hasVisible = true;
          break;
        }
      }
      if (!hasVisible) {
        blocks.push({
          kind: 'blank',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: ''
        });
        return;
      }
      blocks.push({
        kind: 'paragraph',
        spans: spans,
        quoteLines: [],
        codeLang: '',
        rawText: '',
        imageUrl: '',
        imageAlt: ''
      });
    };

    while (pos < normalized.length) {
      const lt: number = normalized.indexOf('<', pos);
      if (lt < 0) {
        pushParagraphHtml(normalized.substring(pos));
        break;
      }
      if (lt > pos) {
        const between: string = normalized.substring(pos, lt);
        if (between.trim().length > 0) {
          pushParagraphHtml(between);
        }
      }
      const gt: number = normalized.indexOf('>', lt + 1);
      if (gt < 0) {
        pushParagraphHtml(normalized.substring(lt));
        break;
      }
      const rawTag: string = normalized.substring(lt + 1, gt).trim();
      if (rawTag.startsWith('/') || rawTag.startsWith('!')) {
        pos = gt + 1;
        continue;
      }
      const spIdx: number = rawTag.search(/\s|\//);
      const tagName: string = (spIdx >= 0 ? rawTag.substring(0, spIdx) : rawTag).toLowerCase();
      const attrs: string = spIdx >= 0 ? rawTag.substring(spIdx) : '';

      if (tagName === 'pre') {
        const closeIdx: number = findMatchingTagClose(normalized, 'pre', gt + 1);
        if (closeIdx < 0) {
          pos = gt + 1;
          continue;
        }
        const inner: string = normalized.substring(gt + 1, closeIdx);
        const langM: RegExpExecArray | null = CODE_LANG_ATTR_RE.exec(inner);
        const lang: string = langM !== null && SAFE_CODE_LANG_RE.test(langM[1]) ? langM[1] : '';
        const strippedCode: string = inner
          .replace(/<br\s*\/?>/gi, '\n')
          .replace(/<[^>]+>/g, '');
        const codeText: string = HtmlEntityUtil.decodeHtmlEntities(strippedCode);
        blocks.push({
          kind: 'code_block',
          spans: [],
          quoteLines: [],
          codeLang: lang,
          rawText: codeText,
          imageUrl: '',
          imageAlt: ''
        });
        pos = closeIdx + 6;
        continue;
      }

      if (tagName === 'blockquote') {
        const closeIdx: number = findMatchingTagClose(normalized, 'blockquote', gt + 1);
        if (closeIdx < 0) {
          pos = gt + 1;
          continue;
        }
        const inner: string = normalized.substring(gt + 1, closeIdx);
        const quoteLines: InlineStyleSpan[][] = [];
        const pRe: RegExp = /<p\b[^>]*>([\s\S]*?)<\/p>/gi;
        let pm: RegExpExecArray | null = pRe.exec(inner);
        while (pm !== null) {
          const lineSpans: InlineStyleSpan[] = [];
          parseInlineHtml(pm[1], emptyStyle(), lineSpans);
          const splitLines: InlineStyleSpan[][] = splitParagraphSpansToLines(lineSpans);
          for (let j = 0; j < splitLines.length; j++) {
            quoteLines.push(splitLines[j]);
          }
          pm = pRe.exec(inner);
        }
        if (quoteLines.length === 0) {
          const fallbackSpans: InlineStyleSpan[] = [];
          parseInlineHtml(inner, emptyStyle(), fallbackSpans);
          const splitLines: InlineStyleSpan[][] = splitParagraphSpansToLines(fallbackSpans);
          for (let j = 0; j < splitLines.length; j++) {
            quoteLines.push(splitLines[j]);
          }
        }
        if (quoteLines.length > 0) {
          blocks.push({
            kind: 'blockquote',
            spans: [],
            quoteLines: quoteLines,
            codeLang: '',
            rawText: '',
            imageUrl: '',
            imageAlt: ''
          });
        }
        pos = closeIdx + 13;
        continue;
      }

      if (tagName === 'p' || tagName === 'div') {
        const closeIdx: number = findMatchingTagClose(normalized, tagName, gt + 1);
        if (closeIdx < 0) {
          pos = gt + 1;
          continue;
        }
        const inner: string = normalized.substring(gt + 1, closeIdx);
        if (tagName === 'div' &&
          (/\bclass\s*=\s*["'][^"']*\b(?:bbs-math|katex-display)\b[^"']*["']/i.test(attrs) ||
            (/\bdata-type\s*=\s*["']block-math["']/i.test(attrs)))) {
          const dataLatexM: RegExpExecArray | null = /\bdata-latex\s*=\s*["']([^"']*)["']/i.exec(attrs);
          if (dataLatexM !== null) {
            blocks.push({
              kind: 'math_block',
              spans: [],
              quoteLines: [],
              codeLang: '',
              rawText: HtmlEntityUtil.decodeHtmlEntities(dataLatexM[1]).trim(),
              imageUrl: '',
              imageAlt: ''
            });
          } else if (/<code\b[^>]*data-math\s*=\s*["']tex["']/i.test(inner)) {
            pushParagraphHtml(inner);
          } else if (/\bkatex\b/i.test(inner)) {
            blocks.push({
              kind: 'math_block',
              spans: [],
              quoteLines: [],
              codeLang: '',
              rawText: '',
              imageUrl: '',
              imageAlt: '',
              mathHtml: inner.trim()
            });
          } else {
            pushParagraphHtml(inner);
          }
          pos = closeIdx + tagName.length + 3;
          continue;
        }
        // Check if paragraph contains an embedded <img> only (skip for reading; preserve for edit markdown)
        if (/<img\b/i.test(inner)) {
          const srcM: RegExpExecArray | null = SRC_ATTR_RE.exec(inner);
          const altM: RegExpExecArray | null = ALT_ATTR_RE.exec(inner);
          const strippedText: string = HtmlEntityUtil.stripHtmlTags(inner).trim();
          if (srcM !== null && strippedText.length === 0) {
            blocks.push({
              kind: 'image',
              spans: [],
              quoteLines: [],
              codeLang: '',
              rawText: '',
              imageUrl: HtmlEntityUtil.decodeHtmlEntities(srcM[1]).trim(),
              imageAlt: altM !== null ? HtmlEntityUtil.decodeHtmlEntities(altM[1]).trim() : ''
            });
            pos = closeIdx + tagName.length + 3;
            continue;
          }
        }
        pushParagraphHtml(inner);
        pos = closeIdx + tagName.length + 3;
        continue;
      }

      if (tagName === 'img') {
        const srcM: RegExpExecArray | null = SRC_ATTR_RE.exec(attrs);
        const altM: RegExpExecArray | null = ALT_ATTR_RE.exec(attrs);
        if (srcM !== null) {
          blocks.push({
            kind: 'image',
            spans: [],
            quoteLines: [],
            codeLang: '',
            rawText: '',
            imageUrl: HtmlEntityUtil.decodeHtmlEntities(srcM[1]).trim(),
            imageAlt: altM !== null ? HtmlEntityUtil.decodeHtmlEntities(altM[1]).trim() : ''
          });
        }
        pos = gt + 1;
        continue;
      }

      if (tagName === 'br') {
        blocks.push({
          kind: 'blank',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: ''
        });
        pos = gt + 1;
        continue;
      }

      // Inline tag at top level: consume until next block tag
      const closeIdx: number = findMatchingTagClose(normalized, tagName, gt + 1);
      if (closeIdx >= 0) {
        const fullInline: string = normalized.substring(lt, closeIdx + tagName.length + 3);
        pushParagraphHtml(fullInline);
        pos = closeIdx + tagName.length + 3;
      } else {
        pos = gt + 1;
      }
    }

    return trimTrailingBlankBlocks(blocks);
  }

  static htmlToMarkdown(rawHtml: string): string {
    const blocks: PreviewBlock[] = BbsHtmlToBlocks.parseHtml(rawHtml);
    const out: string[] = [];
    for (let i = 0; i < blocks.length; i++) {
      const b: PreviewBlock = blocks[i];
      if (b.kind === 'blank') {
        out.push('');
      } else if (b.kind === 'paragraph') {
        out.push(spansToMarkdown(b.spans));
      } else if (b.kind === 'math_block') {
        out.push(`$$\n${b.rawText}\n$$`);
      } else if (b.kind === 'blockquote') {
        for (let j = 0; j < b.quoteLines.length; j++) {
          out.push(`> ${spansToMarkdown(b.quoteLines[j])}`);
        }
      } else if (b.kind === 'code_block') {
        out.push(`\`\`\`${b.codeLang}\n${b.rawText}\n\`\`\``);
      } else if (b.kind === 'image') {
        if (b.imageUrl.length > 0) {
          out.push(`![${b.imageAlt}](${b.imageUrl})`);
        }
      }
    }
    return out.join('\n').trim();
  }
}
