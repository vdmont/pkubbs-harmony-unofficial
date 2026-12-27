import {
  AppError,
  AppErrorCode,
  SafeLogger,
  TranslationProvider,
  TranslationRequest,
  TranslationResult
} from '@pkubbs/common_core';
import { UnauthenticatedHttpClient } from '@pkubbs/common_network';
import { TranslationCacheEntry, TranslationCacheStore } from '@pkubbs/common_storage';
import { HtmlEntityUtil } from '../parser/HtmlEntityUtil';

const MYMEMORY_ENDPOINT: string = 'https://api.mymemory.translated.net/get';
const MAX_CHUNK_CHARS: number = 340;
const CJK_REGEX: RegExp = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/;

function fnv1aHashHex(input: string): string {
  let hash: number = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, '0');
}

function toMyMemoryCode(code: string): string {
  const lower: string = (code ?? '').trim().toLowerCase();
  if (lower.startsWith('en')) {
    return 'en';
  }
  if (lower.startsWith('ko')) {
    return 'ko';
  }
  if (lower.startsWith('ja')) {
    return 'ja';
  }
  return 'zh-CN';
}

function inferSourceCode(text: string, targetCode: string): string {
  if (targetCode === 'zh-CN') {
    return 'en';
  }
  if (CJK_REGEX.test(text)) {
    return 'zh-CN';
  }
  return 'en';
}

function splitIntoChunks(text: string): string[] {
  if (text.length <= MAX_CHUNK_CHARS) {
    return [text];
  }
  const paragraphs: string[] = text.split('\n');
  const chunks: string[] = [];
  let current: string = '';
  for (let i = 0; i < paragraphs.length; i++) {
    const p: string = paragraphs[i];
    if (p.length <= MAX_CHUNK_CHARS) {
      if (current.length === 0) {
        current = p;
      } else if (current.length + 1 + p.length <= MAX_CHUNK_CHARS) {
        current = `${current}\n${p}`;
      } else {
        chunks.push(current);
        current = p;
      }
    } else {
      if (current.length > 0) {
        chunks.push(current);
        current = '';
      }
      let offset: number = 0;
      while (offset < p.length) {
        chunks.push(p.substring(offset, Math.min(p.length, offset + MAX_CHUNK_CHARS)));
        offset += MAX_CHUNK_CHARS;
      }
    }
  }
  if (current.length > 0) {
    chunks.push(current);
  }
  return chunks;
}

/**
 * Free public online translation provider backed by MyMemory REST API (no API key required).
 * Strictly cookie-free via `UnauthenticatedHttpClient`, with chunking & ArkData RDB caching.
 */
export class MyMemoryTranslationProvider implements TranslationProvider {
  readonly id: string = 'mymemory_free';
  private readonly httpClient: UnauthenticatedHttpClient;
  private readonly cacheStore: TranslationCacheStore;

  constructor(httpClient: UnauthenticatedHttpClient, cacheStore: TranslationCacheStore) {
    this.httpClient = httpClient;
    this.cacheStore = cacheStore;
  }

  isConfigured(): boolean {
    return true;
  }

  private buildCacheKey(targetLang: string, text: string): string {
    return `mm|${targetLang}|${fnv1aHashHex(text)}|${text.length}`;
  }

  private async translateSingleChunk(chunk: string, srcCode: string, dstCode: string): Promise<string> {
    if (chunk.trim().length === 0) {
      return chunk;
    }
    const url: string =
      `${MYMEMORY_ENDPOINT}?q=${encodeURIComponent(chunk)}&langpair=${encodeURIComponent(srcCode + '|' + dstCode)}`;
    const bodyText: string = await this.httpClient.getText(url);
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(bodyText) as Record<string, Object | undefined>;
      const statusRaw: Object | undefined = parsed['responseStatus'];
      if (typeof statusRaw === 'number' && statusRaw !== 200) {
        throw new AppError(AppErrorCode.UPSTREAM_SERVER, `MyMemory status ${statusRaw}`, statusRaw);
      }
      const dataRaw: Object | undefined = parsed['responseData'];
      if (dataRaw !== undefined) {
        const dataObj: Record<string, Object | undefined> = dataRaw as Record<string, Object | undefined>;
        const txtRaw: Object | undefined = dataObj['translatedText'];
        if (typeof txtRaw === 'string' && txtRaw.trim().length > 0) {
          return HtmlEntityUtil.decodeHtmlEntities(txtRaw).trim();
        }
      }
    } catch (err) {
      if (err instanceof AppError) {
        throw err;
      }
      SafeLogger.warn('MyMemoryTranslationProvider failed to parse response');
    }
    throw new AppError(AppErrorCode.UNKNOWN, 'Empty MyMemory translation response');
  }

  async translate(request: TranslationRequest): Promise<TranslationResult> {
    const sourceText: string = request.text.trim();
    if (sourceText.length === 0) {
      return {
        originalText: request.text,
        translatedText: request.text,
        targetLang: request.targetLang,
        providerId: this.id,
        fromCache: true
      };
    }

    const dstCode: string = toMyMemoryCode(request.targetLang);
    const cacheKey: string = this.buildCacheKey(dstCode, sourceText);
    const cached: TranslationCacheEntry | null = await this.cacheStore.get(cacheKey);
    if (cached !== null) {
      return {
        originalText: request.text,
        translatedText: cached.translatedText,
        targetLang: request.targetLang,
        providerId: cached.providerId,
        fromCache: true
      };
    }

    const srcCode: string = request.sourceLang === 'auto' || request.sourceLang.length === 0
      ? inferSourceCode(sourceText, dstCode)
      : toMyMemoryCode(request.sourceLang);

    const chunks: string[] = splitIntoChunks(sourceText);
    const outChunks: string[] = [];
    for (let i = 0; i < chunks.length; i++) {
      outChunks.push(await this.translateSingleChunk(chunks[i], srcCode, dstCode));
    }
    const merged: string = outChunks.join('\n').trim();
    await this.cacheStore.put(cacheKey, dstCode, merged, this.id);
    return {
      originalText: request.text,
      translatedText: merged,
      targetLang: request.targetLang,
      providerId: this.id,
      fromCache: false
    };
  }
}
