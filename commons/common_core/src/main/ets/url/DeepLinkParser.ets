import { DeepLinkTarget } from '../model/BbsModels';

const ALLOWED_HOST: string = 'bbs.pku.edu.cn';
const RESERVED_BOARD_SLUGS: string[] = ['new', 'highlights', 'all', 'hot', 'search', 'favorites'];
const TOPIC_OR_POST_REGEX: RegExp = /^\/(topics|posts)\/([A-Za-z0-9_-]{1,64})(?:\/.*)?$/;
const BOARD_REGEX: RegExp = /^\/boards\/([A-Za-z0-9._-]{1,64})(?:\/.*)?$/;

/**
 * Parses an incoming HarmonyOS Want URI into an internal PKU BBS route target.
 * Strictly accepts only https://bbs.pku.edu.cn paths for /topics/, /posts/, and /boards/.
 */
export class DeepLinkParser {
  static parse(rawUri: string): DeepLinkTarget | null {
    const trimmed: string = (rawUri ?? '').trim();
    if (trimmed.length === 0) {
      return null;
    }
    const lower: string = trimmed.toLowerCase();
    const prefix: string = `https://${ALLOWED_HOST}`;
    if (!lower.startsWith(prefix)) {
      return null;
    }
    const afterHost: string = trimmed.substring(prefix.length);
    if (afterHost.length === 0 || (afterHost.charAt(0) !== '/' && afterHost.charAt(0) !== '?' && afterHost.charAt(0) !== '#')) {
      return null;
    }
    const queryIdx: number = afterHost.indexOf('?');
    const hashIdx: number = afterHost.indexOf('#');
    let endIdx: number = afterHost.length;
    if (queryIdx >= 0 && queryIdx < endIdx) {
      endIdx = queryIdx;
    }
    if (hashIdx >= 0 && hashIdx < endIdx) {
      endIdx = hashIdx;
    }
    const pathOnly: string = afterHost.substring(0, endIdx).replace(/\/+$/, '');
    if (pathOnly.length === 0) {
      return null;
    }

    const topicMatch: RegExpExecArray | null = TOPIC_OR_POST_REGEX.exec(pathOnly);
    if (topicMatch !== null) {
      const segment: string = topicMatch[1];
      const id: string = topicMatch[2];
      return {
        kind: 'thread',
        path: `/${segment}/${id}`,
        slug: '',
        titleHint: ''
      };
    }

    const boardMatch: RegExpExecArray | null = BOARD_REGEX.exec(pathOnly);
    if (boardMatch !== null) {
      const slug: string = boardMatch[1];
      const lowerSlug: string = slug.toLowerCase();
      if (RESERVED_BOARD_SLUGS.indexOf(lowerSlug) >= 0) {
        return null;
      }
      return {
        kind: 'board',
        path: `/boards/${slug}`,
        slug: slug,
        titleHint: slug
      };
    }

    return null;
  }
}
