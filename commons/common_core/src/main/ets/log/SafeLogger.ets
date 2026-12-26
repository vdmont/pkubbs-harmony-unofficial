import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x10B5;
const LOG_TAG: string = 'PKUBBS';

const SENSITIVE_HEADER_PATTERN: RegExp =
  /(cookie|set-cookie|authorization|x-api-key)\s*[:=]\s*[^\r\n]+/gi;
const SENSITIVE_KV_PATTERN: RegExp =
  /(password|passwd|pwd|token|session|phpsessid|skey|ticket|secret)\s*[:=]\s*[^\s;,&"']+/gi;

export function redactSensitiveText(input: string): string {
  if (input.length === 0) {
    return input;
  }
  const step1: string = input.replace(SENSITIVE_HEADER_PATTERN, '$1=[REDACTED]');
  return step1.replace(SENSITIVE_KV_PATTERN, '$1=[REDACTED]');
}

export function sanitizeUrlForLog(rawUrl: string): string {
  const trimmed: string = rawUrl.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const queryIdx: number = trimmed.indexOf('?');
  const hashIdx: number = trimmed.indexOf('#');
  let cutIdx: number = trimmed.length;
  if (queryIdx >= 0 && queryIdx < cutIdx) {
    cutIdx = queryIdx;
  }
  if (hashIdx >= 0 && hashIdx < cutIdx) {
    cutIdx = hashIdx;
  }
  return trimmed.substring(0, cutIdx);
}

export class SafeLogger {
  static debug(message: string): void {
    hilog.debug(LOG_DOMAIN, LOG_TAG, '%{public}s', redactSensitiveText(message));
  }

  static info(message: string): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, '%{public}s', redactSensitiveText(message));
  }

  static warn(message: string): void {
    hilog.warn(LOG_DOMAIN, LOG_TAG, '%{public}s', redactSensitiveText(message));
  }

  static error(message: string): void {
    hilog.error(LOG_DOMAIN, LOG_TAG, '%{public}s', redactSensitiveText(message));
  }
}
