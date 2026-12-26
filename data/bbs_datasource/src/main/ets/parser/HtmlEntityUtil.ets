export class HtmlEntityUtil {
  static decodeHtmlEntities(input: string): string {
    if (input.indexOf('&') < 0) {
      return input;
    }
    let out: string = input
      .replace(/&nbsp;/gi, ' ')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;/g, "'")
      .replace(/&apos;/gi, "'");
    out = out.replace(/&#x([0-9a-fA-F]+);/g, (_match: string, hex: string): string => {
      const code: number = parseInt(hex, 16);
      if (isNaN(code) || code <= 0 || code > 0x10FFFF) {
        return '';
      }
      return String.fromCodePoint(code);
    });
    out = out.replace(/&#(\d+);/g, (_match: string, dec: string): string => {
      const code: number = parseInt(dec, 10);
      if (isNaN(code) || code <= 0 || code > 0x10FFFF) {
        return '';
      }
      return String.fromCodePoint(code);
    });
    out = out.replace(/&amp;/gi, '&');
    return out;
  }

  static stripHtmlTags(input: string): string {
    if (input.length === 0) {
      return '';
    }
    const withoutTags: string = input.replace(/<[^>]+>/g, ' ');
    return HtmlEntityUtil.decodeHtmlEntities(withoutTags).replace(/\s+/g, ' ').trim();
  }

  static htmlToReadableText(html: string): string {
    if (html.length === 0) {
      return '';
    }
    let text: string = html
      .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, '')
      .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, '')
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/(?:p|div|li|blockquote|h[1-6]|tr)>/gi, '\n')
      .replace(/<[^>]+>/g, '');
    text = HtmlEntityUtil.decodeHtmlEntities(text).replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    const lines: string[] = text.split('\n');
    const cleaned: string[] = [];
    let blankRun: number = 0;
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].replace(/\s+$/g, '');
      if (line.trim().length === 0) {
        blankRun++;
        if (blankRun <= 1) {
          cleaned.push('');
        }
      } else {
        blankRun = 0;
        cleaned.push(line);
      }
    }
    return cleaned.join('\n').trim();
  }

  static formatCompactTime(raw: string): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    // Convert ISO-like strings (e.g. 2026-12-26T05:30:00.000Z) concisely
    const isoMatch: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(trimmed);
    if (isoMatch !== null) {
      return `${isoMatch[2]}-${isoMatch[3]} ${isoMatch[4]}:${isoMatch[5]}`;
    }
    return trimmed;
  }
}
