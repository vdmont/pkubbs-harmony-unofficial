export const PKU_BBS_ORIGIN: string = 'https://bbs.pku.edu.cn';
export const PKU_BBS_HOST: string = 'bbs.pku.edu.cn';
export const PKU_IAAA_HOST: string = 'iaaa.pku.edu.cn';
export const PKU_BBS_HOME_URL: string = 'https://bbs.pku.edu.cn/home';
export const PKU_BBS_IAAA_REMEMBER_URL: string = 'https://bbs.pku.edu.cn/auth/iaaa?remember=1';

export interface ParsedUrlParts {
  scheme: string;
  host: string;
}

export class HostAllowlist {
  static parseSchemeAndHost(rawUrl: string): ParsedUrlParts | null {
    const trimmed: string = rawUrl.trim();
    const schemeSep: number = trimmed.indexOf('://');
    if (schemeSep <= 0) {
      return null;
    }
    const scheme: string = trimmed.substring(0, schemeSep).toLowerCase();
    const afterScheme: string = trimmed.substring(schemeSep + 3);
    if (afterScheme.length === 0) {
      return null;
    }
    let endIdx: number = afterScheme.length;
    const slashIdx: number = afterScheme.indexOf('/');
    const queryIdx: number = afterScheme.indexOf('?');
    const hashIdx: number = afterScheme.indexOf('#');
    if (slashIdx >= 0 && slashIdx < endIdx) {
      endIdx = slashIdx;
    }
    if (queryIdx >= 0 && queryIdx < endIdx) {
      endIdx = queryIdx;
    }
    if (hashIdx >= 0 && hashIdx < endIdx) {
      endIdx = hashIdx;
    }
    let authority: string = afterScheme.substring(0, endIdx);
    const atIdx: number = authority.lastIndexOf('@');
    if (atIdx >= 0) {
      authority = authority.substring(atIdx + 1);
    }
    const colonIdx: number = authority.indexOf(':');
    const host: string = (colonIdx >= 0 ? authority.substring(0, colonIdx) : authority).toLowerCase();
    if (host.length === 0) {
      return null;
    }
    return { scheme: scheme, host: host };
  }

  /**
   * Strict cookie-domain guard for writing Set-Cookie headers back to ArkWeb:
   * allows host-only cookies (empty/undefined) or exact bbs.pku.edu.cn / .bbs.pku.edu.cn.
   */
  static isCookieDomainAllowedForBbs(domain: string | undefined): boolean {
    if (domain === undefined) {
      return true;
    }
    const normalized: string = domain.trim().toLowerCase();
    if (normalized.length === 0) {
      return true;
    }
    return normalized === PKU_BBS_HOST || normalized === `.${PKU_BBS_HOST}`;
  }

  /**
   * Strict boundary: PKU BBS session cookies may ONLY be sent over HTTPS to bbs.pku.edu.cn.
   */
  static isBbsCookieHost(rawUrl: string): boolean {
    const parts: ParsedUrlParts | null = HostAllowlist.parseSchemeAndHost(rawUrl);
    if (parts === null) {
      return false;
    }
    return parts.scheme === 'https' && parts.host === PKU_BBS_HOST;
  }

  /**
   * Tightened after Phase 0 M0.1: Login WebView allows HTTPS navigation strictly to
   * verified exact hosts bbs.pku.edu.cn and iaaa.pku.edu.cn (plus about:blank).
   */
  static isWebLoginUrlAllowed(rawUrl: string): boolean {
    const trimmed: string = rawUrl.trim().toLowerCase();
    if (trimmed === 'about:blank') {
      return true;
    }
    const parts: ParsedUrlParts | null = HostAllowlist.parseSchemeAndHost(rawUrl);
    if (parts === null) {
      return false;
    }
    if (parts.scheme !== 'https') {
      return false;
    }
    return parts.host === PKU_BBS_HOST || parts.host === PKU_IAAA_HOST;
  }

  /**
   * Safely resolves a relative path onto https://bbs.pku.edu.cn while rejecting
   * protocol-relative URLs (//evil.com) and non-BBS external origins.
   */
  static resolveBbsRelativePath(baseOrigin: string, rawPath: string): string | null {
    const trimmed: string = rawPath.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const lower: string = trimmed.toLowerCase();
    if (lower.startsWith('javascript:') || lower.startsWith('mailto:') || lower.startsWith('data:') ||
      lower.startsWith('tel:') || lower.startsWith('#')) {
      return null;
    }
    if (trimmed.startsWith('//')) {
      return null;
    }
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      return HostAllowlist.isBbsCookieHost(trimmed) ? trimmed : null;
    }
    const cleanBase: string = baseOrigin.endsWith('/') ? baseOrigin.substring(0, baseOrigin.length - 1) : baseOrigin;
    const candidate: string = trimmed.startsWith('/') ? `${cleanBase}${trimmed}` : `${cleanBase}/${trimmed}`;
    return HostAllowlist.isBbsCookieHost(candidate) ? candidate : null;
  }

  /**
   * Extracts sorted unique cookie NAMES ONLY — never returns cookie values.
   */
  static extractCookieNames(rawCookieHeader: string): string[] {
    if (rawCookieHeader.trim().length === 0) {
      return [];
    }
    const seen: Set<string> = new Set<string>();
    const pairs: string[] = rawCookieHeader.split(';');
    for (let i = 0; i < pairs.length; i++) {
      const pair: string = pairs[i].trim();
      const eqIdx: number = pair.indexOf('=');
      if (eqIdx > 0) {
        const name: string = pair.substring(0, eqIdx).trim();
        if (name.length > 0) {
          seen.add(name);
        }
      }
    }
    const names: string[] = [];
    seen.forEach((value: string) => {
      names.push(value);
    });
    names.sort();
    return names;
  }

  /**
   * Extracts cookie NAMES ONLY from Set-Cookie response header(s).
   */
  static extractSetCookieNames(rawSetCookie: string | string[] | undefined): string[] {
    if (rawSetCookie === undefined) {
      return [];
    }
    const entries: string[] = Array.isArray(rawSetCookie) ? rawSetCookie : [rawSetCookie];
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < entries.length; i++) {
      const firstPart: string = entries[i].split(';')[0].trim();
      const eqIdx: number = firstPart.indexOf('=');
      if (eqIdx > 0) {
        const name: string = firstPart.substring(0, eqIdx).trim();
        if (name.length > 0) {
          seen.add(name);
        }
      }
    }
    const names: string[] = [];
    seen.forEach((value: string) => {
      names.push(value);
    });
    names.sort();
    return names;
  }
}
