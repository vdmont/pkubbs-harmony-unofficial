import { SafeLogger, UserProfileSummary } from '@pkubbs/common_core';
import { HtmlEntityUtil } from './HtmlEntityUtil';
import { NuxtDevalueParser, NuxtValue } from './NuxtDevalueParser';

const NOTICE_DIGIT_REGEX: RegExp = /<span\b[^>]*class\s*=\s*["'][^"']*\bnotice-digit\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i;

function firstNonEmpty(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

function extractUnreadFromNuxt(root: NuxtValue): number {
  const unreadNode: NuxtValue | null = NuxtDevalueParser.findFirstObjectProperty(root, 'unread');
  if (unreadNode === null || unreadNode.isNull()) {
    return -1;
  }
  if (unreadNode.kind === 'number') {
    const n: number = unreadNode.asNumber(-1);
    return n >= 0 ? Math.floor(n) : -1;
  }
  if (unreadNode.kind === 'object') {
    const total: number = unreadNode.get('total')?.asNumber(-1) ?? -1;
    if (total >= 0) {
      return Math.floor(total);
    }
    const count: number = unreadNode.get('count')?.asNumber(-1) ?? -1;
    if (count >= 0) {
      return Math.floor(count);
    }
    const mail: number = unreadNode.get('mail')?.asNumber(0) ?? 0;
    const notice: number = unreadNode.get('notifications')?.asNumber(
      unreadNode.get('notice')?.asNumber(0) ?? 0
    ) ?? 0;
    const replies: number = unreadNode.get('replies')?.asNumber(0) ?? 0;
    const mentions: number = unreadNode.get('mentions')?.asNumber(0) ?? 0;
    const sum: number = mail + notice + replies + mentions;
    if (sum >= 0 && (mail > 0 || notice > 0 || replies > 0 || mentions > 0)) {
      return Math.floor(sum);
    }
  }
  return -1;
}

function extractUnreadFromSsr(html: string): number {
  const m: RegExpExecArray | null = NOTICE_DIGIT_REGEX.exec(html);
  if (m === null) {
    return 0;
  }
  const text: string = HtmlEntityUtil.stripHtmlTags(m[1]).trim();
  if (text.length === 0) {
    return 0;
  }
  const num: number = parseInt(text, 10);
  return !isNaN(num) && num >= 0 ? num : 0;
}

function findUserObject(root: NuxtValue): NuxtValue | null {
  // BFS looking for the logged-in user/profile object carrying nickname/uid/capabilities
  const queue: NuxtValue[] = [root];
  const visited: Set<NuxtValue> = new Set<NuxtValue>();
  let steps: number = 0;
  let bestCandidate: NuxtValue | null = null;
  let bestScore: number = 0;

  while (queue.length > 0 && steps < 2500) {
    const cur: NuxtValue | undefined = queue.shift();
    if (cur === undefined || visited.has(cur)) {
      continue;
    }
    visited.add(cur);
    steps++;

    if (cur.kind === 'object') {
      const nick: string = cur.get('nickname')?.asString() ?? '';
      const uid: string = cur.get('uid')?.asString() ?? '';
      const hasCaps: boolean = cur.get('capabilities') !== null;
      const hasPostCount: boolean = cur.get('postCount') !== null;
      const hasAvatarId: boolean = cur.get('avatarId') !== null;
      const hasVerified: boolean = cur.get('verified') !== null;
      const hasInstitution: boolean = cur.get('institution') !== null;
      let score: number = 0;
      if (nick.length > 0) {
        score += 3;
      }
      if (uid.length > 0 && uid !== '0') {
        score += 2;
      }
      if (hasCaps) {
        score += 4;
      }
      if (hasPostCount) {
        score += 2;
      }
      if (hasAvatarId) {
        score += 1;
      }
      if (hasVerified) {
        score += 1;
      }
      if (hasInstitution) {
        score += 2;
      }
      if (score >= 6 && score > bestScore) {
        bestScore = score;
        bestCandidate = cur;
        if (score >= 12) {
          return bestCandidate;
        }
      }
      const keys: string[] = cur.keys();
      for (let i = 0; i < keys.length; i++) {
        const val: NuxtValue | null = cur.get(keys[i]);
        if (val !== null && (val.kind === 'object' || val.kind === 'array')) {
          queue.push(val);
        }
      }
    } else if (cur.kind === 'array') {
      const arr: NuxtValue[] = cur.asArray();
      for (let i = 0; i < arr.length && i < 60; i++) {
        const item: NuxtValue = arr[i];
        if (item.kind === 'object' || item.kind === 'array') {
          queue.push(item);
        }
      }
    }
  }
  return bestCandidate;
}

export class UserProfileParser {
  static parse(html: string): UserProfileSummary | null {
    const nuxtRoot: NuxtValue = NuxtDevalueParser.parseNuxtData(html);
    const nuxtUnread: number = extractUnreadFromNuxt(nuxtRoot);
    const ssrUnread: number = extractUnreadFromSsr(html);
    const unreadCount: number = nuxtUnread >= 0 ? nuxtUnread : ssrUnread;

    const userNode: NuxtValue | null = findUserObject(nuxtRoot);
    const uidNode: NuxtValue | null = userNode !== null ? userNode.get('uid') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'uid');
    const nickNode: NuxtValue | null = userNode !== null ? userNode.get('nickname') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'nickname');
    const avatarIdNode: NuxtValue | null = userNode !== null ? userNode.get('avatarId') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'avatarId');
    const levelNode: NuxtValue | null = userNode !== null ? userNode.get('level') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'level');
    const postCountNode: NuxtValue | null = userNode !== null ? userNode.get('postCount') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'postCount');
    const verifiedNode: NuxtValue | null = userNode !== null ? userNode.get('verified') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'verified');
    const instNode: NuxtValue | null = userNode !== null ? userNode.get('institution') : NuxtDevalueParser.findFirstObjectProperty(nuxtRoot, 'institution');

    const uid: string = (uidNode?.asString() ?? '').trim();
    const nickname: string = HtmlEntityUtil.decodeHtmlEntities((nickNode?.asString() ?? '').trim());
    const avatarIdNum: number = avatarIdNode?.asNumber(0) ?? 0;
    const avatarUrl: string = avatarIdNum > 0 ? `/media/avatars/${Math.floor(avatarIdNum)}` : '';
    const levelRaw: string = levelNode !== null ? firstNonEmpty(levelNode.asString(), '') : '';
    const level: string = HtmlEntityUtil.decodeHtmlEntities(levelRaw.trim());
    const postCount: number = Math.max(0, Math.floor(postCountNode?.asNumber(0) ?? 0));
    const verified: boolean = verifiedNode?.asBoolean(false) ?? false;
    const institution: string = HtmlEntityUtil.decodeHtmlEntities((instNode?.asString() ?? '').trim());

    if (nickname.length === 0 && uid.length === 0 && unreadCount === 0) {
      return null;
    }

    // Strictly redacted diagnostic log — NEVER log nickname, uid, institution, or csrf
    SafeLogger.info(
      `[DATA] Profile parsed: hasNick=${nickname.length > 0} hasAvatar=${avatarUrl.length > 0} ` +
      `verified=${verified} posts=${postCount} unread=${unreadCount}`
    );

    return {
      uid: uid,
      nickname: nickname,
      avatarUrl: avatarUrl,
      level: level,
      postCount: postCount,
      verified: verified,
      institution: institution,
      unreadCount: unreadCount,
      fetchedAt: Date.now()
    };
  }
}
