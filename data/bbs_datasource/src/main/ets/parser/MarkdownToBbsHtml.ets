export const HTML_MAX_BYTES: number = 1048576;
export const MAX_ATTACHMENTS_PER_POST: number = 20;
export const MAX_UPLOAD_BYTES: number = 20971520;
export const MAX_IMAGE_SIDE_PX: number = 4096;

export const PKU_ANSI_COLORS_PRIMARY: string[] = [
  '#000000',
  '#c00000',
  '#00c000',
  '#c0c000',
  '#0000c0',
  '#c000c0',
  '#00c0c0',
  '#c0c0c0'
];

export const PKU_ANSI_COLORS_BRIGHT: string[] = [
  '#404040',
  '#ff4040',
  '#40ff40',
  '#ffff40',
  '#4040ff',
  '#ff40ff',
  '#40ffff',
  '#fefefe'
];

export interface InlineStyleSpan {
  text: string;
  bold: boolean;
  italic: boolean;
  underline: boolean;
  strike: boolean;
  code: boolean;
  math: boolean;
  color: string;
  bgColor: string;
  linkUrl: string;
  mathHtml?: string;
}

export type PreviewBlockKind = 'paragraph' | 'blockquote' | 'code_block' | 'math_block' | 'image' | 'blank';

export interface PreviewBlock {
  kind: PreviewBlockKind;
  spans: InlineStyleSpan[];
  quoteLines: InlineStyleSpan[][];
  codeLang: string;
  rawText: string;
  imageUrl: string;
  imageAlt: string;
  mathHtml?: string;
}

const SAFE_MEDIA_PATH_RE: RegExp = /^\/media\/(?:attachments\/[1-9]\d*|uploads\/[1-9]\d*|highlights\/[1-9]\d*\/[1-9]\d*)$/;
const SAFE_CODE_LANG_RE: RegExp = /^[a-zA-Z0-9_+-]{1,30}$/;
const SAFE_HEX_COLOR_RE: RegExp = /^#[0-9a-fA-F]{6}$/;
const SAFE_LINK_HREF_RE: RegExp = /^(https?:\/\/|\/)/i;
const IMAGE_LINE_RE: RegExp = /^!\[([^\]]*)\]\(([^)\s]+)\)$/;

interface ActiveInlineStyle {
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

function defaultStyle(): ActiveInlineStyle {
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

function cloneStyle(s: ActiveInlineStyle): ActiveInlineStyle {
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

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function pushSpan(out: InlineStyleSpan[], text: string, style: ActiveInlineStyle): void {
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

function findInlineDollarClose(text: string, start: number): number {
  let idx: number = start;
  while (idx < text.length) {
    const ch: string = text.charAt(idx);
    if (ch === '\\' && idx + 1 < text.length) {
      idx += 2;
      continue;
    }
    if (ch === '$') {
      if (idx === start) {
        return -1;
      }
      if (text.charAt(idx - 1) === ' ') {
        return -1;
      }
      return idx;
    }
    idx++;
  }
  return -1;
}

function parseInlineWithStyle(text: string, style: ActiveInlineStyle, out: InlineStyleSpan[]): void {
  let pos: number = 0;
  let plainBuf: string = '';

  const flushPlain = (): void => {
    if (plainBuf.length > 0) {
      pushSpan(out, plainBuf, style);
      plainBuf = '';
    }
  };

  while (pos < text.length) {
    // 1. Inline code: `...` (no nested markdown)
    if (text.charAt(pos) === '`') {
      const end: number = text.indexOf('`', pos + 1);
      if (end > pos + 1) {
        flushPlain();
        const codeStyle: ActiveInlineStyle = cloneStyle(style);
        codeStyle.code = true;
        pushSpan(out, text.substring(pos + 1, end), codeStyle);
        pos = end + 1;
        continue;
      }
    }

    // 2. Inline math: $...$ (non-empty, not bounded by spaces)
    if (text.charAt(pos) === '$' && pos + 1 < text.length && text.charAt(pos + 1) !== '$' && text.charAt(pos + 1) !== ' ') {
      const end: number = findInlineDollarClose(text, pos + 1);
      if (end > pos + 1) {
        flushPlain();
        const mathStyle: ActiveInlineStyle = cloneStyle(style);
        mathStyle.math = true;
        pushSpan(out, text.substring(pos + 1, end), mathStyle);
        pos = end + 1;
        continue;
      }
    }

    // 3. Text color: [color=#RRGGBB]...[/color]
    if (text.startsWith('[color=', pos) && pos + 15 <= text.length) {
      const closeBracket: number = text.indexOf(']', pos + 7);
      if (closeBracket === pos + 14) {
        const hex: string = text.substring(pos + 7, closeBracket);
        const endTag: number = text.indexOf('[/color]', closeBracket + 1);
        if (SAFE_HEX_COLOR_RE.test(hex) && endTag > closeBracket) {
          flushPlain();
          const cStyle: ActiveInlineStyle = cloneStyle(style);
          cStyle.color = hex.toLowerCase();
          parseInlineWithStyle(text.substring(closeBracket + 1, endTag), cStyle, out);
          pos = endTag + 8;
          continue;
        }
      }
    }

    // 4. Background color: [bg=#RRGGBB]...[/bg]
    if (text.startsWith('[bg=', pos) && pos + 12 <= text.length) {
      const closeBracket: number = text.indexOf(']', pos + 4);
      if (closeBracket === pos + 11) {
        const hex: string = text.substring(pos + 4, closeBracket);
        const endTag: number = text.indexOf('[/bg]', closeBracket + 1);
        if (SAFE_HEX_COLOR_RE.test(hex) && endTag > closeBracket) {
          flushPlain();
          const bgStyle: ActiveInlineStyle = cloneStyle(style);
          bgStyle.bgColor = hex.toLowerCase();
          parseInlineWithStyle(text.substring(closeBracket + 1, endTag), bgStyle, out);
          pos = endTag + 5;
          continue;
        }
      }
    }

    // 5. Bold: **...**
    if (text.startsWith('**', pos)) {
      const end: number = text.indexOf('**', pos + 2);
      if (end > pos + 2) {
        flushPlain();
        const bStyle: ActiveInlineStyle = cloneStyle(style);
        bStyle.bold = true;
        parseInlineWithStyle(text.substring(pos + 2, end), bStyle, out);
        pos = end + 2;
        continue;
      }
    }

    // 6. Underline: ++...++
    if (text.startsWith('++', pos)) {
      const end: number = text.indexOf('++', pos + 2);
      if (end > pos + 2) {
        flushPlain();
        const uStyle: ActiveInlineStyle = cloneStyle(style);
        uStyle.underline = true;
        parseInlineWithStyle(text.substring(pos + 2, end), uStyle, out);
        pos = end + 2;
        continue;
      }
    }

    // 7. Strikethrough: ~~...~~
    if (text.startsWith('~~', pos)) {
      const end: number = text.indexOf('~~', pos + 2);
      if (end > pos + 2) {
        flushPlain();
        const sStyle: ActiveInlineStyle = cloneStyle(style);
        sStyle.strike = true;
        parseInlineWithStyle(text.substring(pos + 2, end), sStyle, out);
        pos = end + 2;
        continue;
      }
    }

    // 8. Italic: *...*
    if (text.charAt(pos) === '*' && (pos + 1 < text.length && text.charAt(pos + 1) !== '*')) {
      const end: number = text.indexOf('*', pos + 1);
      if (end > pos + 1) {
        flushPlain();
        const iStyle: ActiveInlineStyle = cloneStyle(style);
        iStyle.italic = true;
        parseInlineWithStyle(text.substring(pos + 1, end), iStyle, out);
        pos = end + 1;
        continue;
      }
    }

    // 9. Link: [label](href) (skip when preceded by '!' so rejected image syntax stays literal text)
    if (text.charAt(pos) === '[' && !(pos > 0 && text.charAt(pos - 1) === '!')) {
      const mid: number = text.indexOf('](', pos + 1);
      if (mid > pos + 1) {
        const closeParen: number = text.indexOf(')', mid + 2);
        if (closeParen > mid + 2) {
          const label: string = text.substring(pos + 1, mid);
          const href: string = text.substring(mid + 2, closeParen).trim();
          if (SAFE_LINK_HREF_RE.test(href)) {
            flushPlain();
            const lStyle: ActiveInlineStyle = cloneStyle(style);
            lStyle.linkUrl = href;
            parseInlineWithStyle(label, lStyle, out);
            pos = closeParen + 1;
            continue;
          }
        }
      }
    }

    plainBuf += text.charAt(pos);
    pos++;
  }

  flushPlain();
}

function renderSpanHtml(span: InlineStyleSpan): string {
  const safeText: string = escapeHtml(span.text);
  if (span.math) {
    return `<code data-math="math">${safeText}</code>`;
  }
  if (span.code) {
    return `<code>${safeText}</code>`;
  }
  let out: string = safeText;
  if (span.color.length > 0 && SAFE_HEX_COLOR_RE.test(span.color)) {
    out = `<span style="color: ${span.color}">${out}</span>`;
  }
  if (span.bgColor.length > 0 && SAFE_HEX_COLOR_RE.test(span.bgColor)) {
    out = `<span style="background-color: ${span.bgColor}">${out}</span>`;
  }
  if (span.strike) {
    out = `<s>${out}</s>`;
  }
  if (span.underline) {
    out = `<u>${out}</u>`;
  }
  if (span.italic) {
    out = `<em>${out}</em>`;
  }
  if (span.bold) {
    out = `<strong>${out}</strong>`;
  }
  if (span.linkUrl.length > 0 && SAFE_LINK_HREF_RE.test(span.linkUrl)) {
    out = `<a href="${escapeHtml(span.linkUrl)}">${out}</a>`;
  }
  return out;
}

function renderSpansHtml(spans: InlineStyleSpan[]): string {
  const parts: string[] = [];
  for (let i = 0; i < spans.length; i++) {
    parts.push(renderSpanHtml(spans[i]));
  }
  return parts.join('');
}

/**
 * Converts lightweight Markdown + PKU BBS color/math tokens into verified
 * TipTap-compatible BBS HTML (`CfgcJJPS.js` / `B_1BWyBz.js` / `ixsnlR9I.js`).
 * Produces both a native ArkUI preview AST and XSS-escaped HTML.
 */
export class MarkdownToBbsHtml {
  static parseInline(line: string): InlineStyleSpan[] {
    const out: InlineStyleSpan[] = [];
    parseInlineWithStyle(line, defaultStyle(), out);
    return out;
  }

  static parseBlocks(source: string): PreviewBlock[] {
    const normalized: string = source.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    const lines: string[] = normalized.split('\n');
    const blocks: PreviewBlock[] = [];
    let i: number = 0;

    while (i < lines.length) {
      const line: string = lines[i];
      const trimmed: string = line.trim();

      // 1. Fenced code block: ```lang ... ```
      if (trimmed.startsWith('```')) {
        const rawLang: string = trimmed.substring(3).trim();
        const safeLang: string = SAFE_CODE_LANG_RE.test(rawLang) ? rawLang : '';
        const codeLines: string[] = [];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.push(lines[i]);
          i++;
        }
        if (i < lines.length) {
          i++;
        }
        blocks.push({
          kind: 'code_block',
          spans: [],
          quoteLines: [],
          codeLang: safeLang,
          rawText: codeLines.join('\n'),
          imageUrl: '',
          imageAlt: ''
        });
        continue;
      }

      // 2. Display TeX math block: $$...$$ (single-line or multi-line)
      if (trimmed.startsWith('$$')) {
        if (trimmed.length >= 4 && trimmed.endsWith('$$')) {
          const latex: string = trimmed.substring(2, trimmed.length - 2).trim();
          blocks.push({
            kind: 'math_block',
            spans: [],
            quoteLines: [],
            codeLang: '',
            rawText: latex,
            imageUrl: '',
            imageAlt: ''
          });
          i++;
          continue;
        }
        const mathLines: string[] = [];
        const firstRest: string = trimmed.substring(2);
        if (firstRest.trim().length > 0) {
          mathLines.push(firstRest);
        }
        i++;
        let closed: boolean = false;
        while (i < lines.length) {
          const mLine: string = lines[i];
          const mTrim: string = mLine.trim();
          if (mTrim.endsWith('$$')) {
            const beforeClose: string = mTrim.substring(0, mTrim.length - 2);
            if (beforeClose.trim().length > 0) {
              mathLines.push(beforeClose);
            }
            closed = true;
            i++;
            break;
          }
          mathLines.push(mLine);
          i++;
        }
        if (closed) {
          blocks.push({
            kind: 'math_block',
            spans: [],
            quoteLines: [],
            codeLang: '',
            rawText: mathLines.join('\n').trim(),
            imageUrl: '',
            imageAlt: ''
          });
        } else {
          blocks.push({
            kind: 'paragraph',
            spans: MarkdownToBbsHtml.parseInline(line),
            quoteLines: [],
            codeLang: '',
            rawText: line,
            imageUrl: '',
            imageAlt: ''
          });
          for (let j = 0; j < mathLines.length; j++) {
            blocks.push({
              kind: 'paragraph',
              spans: MarkdownToBbsHtml.parseInline(mathLines[j]),
              quoteLines: [],
              codeLang: '',
              rawText: mathLines[j],
              imageUrl: '',
              imageAlt: ''
            });
          }
        }
        continue;
      }

      // 3. Consecutive blockquote lines: > ...
      if (trimmed.startsWith('>') && (trimmed.length === 1 || trimmed.charAt(1) === ' ')) {
        const quoteLines: InlineStyleSpan[][] = [];
        while (i < lines.length) {
          const qTrim: string = lines[i].trim();
          if (qTrim.startsWith('>') && (qTrim.length === 1 || qTrim.charAt(1) === ' ')) {
            const inner: string = qTrim.length > 2 ? qTrim.substring(2) : '';
            quoteLines.push(MarkdownToBbsHtml.parseInline(inner));
            i++;
          } else {
            break;
          }
        }
        blocks.push({
          kind: 'blockquote',
          spans: [],
          quoteLines: quoteLines,
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: ''
        });
        continue;
      }

      // 4. Standalone image line matching PKU BBS's verified /media/ path regex
      const imgMatch: RegExpExecArray | null = IMAGE_LINE_RE.exec(trimmed);
      if (imgMatch !== null && SAFE_MEDIA_PATH_RE.test(imgMatch[2])) {
        blocks.push({
          kind: 'image',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: trimmed,
          imageUrl: imgMatch[2],
          imageAlt: imgMatch[1]
        });
        i++;
        continue;
      }

      // 5. Blank line
      if (line.length === 0) {
        blocks.push({
          kind: 'blank',
          spans: [],
          quoteLines: [],
          codeLang: '',
          rawText: '',
          imageUrl: '',
          imageAlt: ''
        });
        i++;
        continue;
      }

      // 6. Regular paragraph line
      blocks.push({
        kind: 'paragraph',
        spans: MarkdownToBbsHtml.parseInline(line),
        quoteLines: [],
        codeLang: '',
        rawText: line,
        imageUrl: '',
        imageAlt: ''
      });
      i++;
    }

    return blocks;
  }

  static toHtml(source: string): string {
    const blocks: PreviewBlock[] = MarkdownToBbsHtml.parseBlocks(source);
    const out: string[] = [];
    for (let i = 0; i < blocks.length; i++) {
      const b: PreviewBlock = blocks[i];
      if (b.kind === 'code_block') {
        const cls: string = b.codeLang.length > 0 ? ` class="language-${escapeHtml(b.codeLang)}"` : '';
        out.push(`<pre><code${cls}>${escapeHtml(b.rawText)}</code></pre>`);
      } else if (b.kind === 'math_block') {
        out.push(`<p><code data-math="tex">${escapeHtml(b.rawText)}</code></p>`);
      } else if (b.kind === 'blockquote') {
        const qParts: string[] = [];
        for (let j = 0; j < b.quoteLines.length; j++) {
          const lineHtml: string = renderSpansHtml(b.quoteLines[j]);
          qParts.push(lineHtml.length > 0 ? `<p>${lineHtml}</p>` : '<p><br></p>');
        }
        out.push(`<blockquote>${qParts.join('')}</blockquote>`);
      } else if (b.kind === 'image') {
        out.push(`<p><img src="${escapeHtml(b.imageUrl)}" alt="${escapeHtml(b.imageAlt)}"></p>`);
      } else if (b.kind === 'blank') {
        out.push('<p><br></p>');
      } else {
        out.push(`<p>${renderSpansHtml(b.spans)}</p>`);
      }
    }
    return out.join('');
  }
}
