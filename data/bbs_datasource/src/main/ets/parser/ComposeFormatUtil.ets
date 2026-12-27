import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

export const TITLE_MAX_WIDTH: number = 48;
export const BODY_MAX_CHARS: number = 40000;

function escapeHtmlText(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function byteToHex(b: number): string {
  const hex: string = (b & 0xff).toString(16);
  return hex.length === 1 ? `0${hex}` : hex;
}

export class ComposeFormatUtil {
  /**
   * Matches PKU BBS CarYcOkm.js: codePoint > 255 counts as 2, otherwise 1.
   * Max allowed width is 48 (24 Chinese chars or 48 ASCII chars).
   */
  static computeTitleWidth(title: string): number {
    const trimmed: string = title.trim();
    let total: number = 0;
    for (let i = 0; i < trimmed.length; i++) {
      const code: number | undefined = trimmed.codePointAt(i);
      if (code === undefined) {
        continue;
      }
      total += code > 255 ? 2 : 1;
      if (code > 0xffff) {
        i++;
      }
    }
    return total;
  }

  /**
   * Matches PKU BBS CarYcOkm.js: prefixes "Re: " if not already present.
   */
  static formatReplyTitle(originalTitle: string): string {
    const trimmed: string = originalTitle.trim();
    if (trimmed.length === 0) {
      return 'Re: ';
    }
    return trimmed.startsWith('Re: ') ? trimmed : `Re: ${trimmed}`;
  }

  /**
   * Safely escapes plain text into clean paragraph HTML for PKU BBS PostForm `html` field.
   */
  static plainTextToBbsHtml(plain: string): string {
    const normalized: string = plain.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    const lines: string[] = normalized.split('\n');
    const parts: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      if (line.length === 0) {
        parts.push('<p><br></p>');
      } else {
        parts.push(`<p>${escapeHtmlText(line)}</p>`);
      }
    }
    return parts.join('');
  }

  /**
   * Generates a 32-char lowercase hex idempotency key (`submissionKey`) matching CarYcOkm.js.
   */
  static generateSubmissionKey(): string {
    try {
      const rand: cryptoFramework.Random = cryptoFramework.createRandom();
      const blob: cryptoFramework.DataBlob = rand.generateRandomSync(16);
      const bytes: Uint8Array = blob.data;
      let out: string = '';
      for (let i = 0; i < bytes.length; i++) {
        out += byteToHex(bytes[i]);
      }
      if (out.length === 32) {
        return out;
      }
    } catch (_err) {
      // Fallback below if crypto RNG is unavailable in a restricted context
    }
    const ts: string = Date.now().toString(16);
    let fallback: string = ts;
    while (fallback.length < 32) {
      fallback += Math.floor(Math.random() * 16).toString(16);
    }
    return fallback.substring(0, 32);
  }

  /**
   * Extracts the CSRF token from SSR `__NUXT_DATA__` strictly in memory.
   * NEVER log the returned value.
   */
  static extractCsrfTokenFromHtml(html: string): string {
    if (html.length === 0) {
      return '';
    }
    const root: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const csrfNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'csrf');
    if (csrfNode !== null && csrfNode.kind === 'string') {
      const token: string = csrfNode.asString().trim();
      if (token.length > 0 && token.length <= 256) {
        return token;
      }
    }
    return '';
  }
}
