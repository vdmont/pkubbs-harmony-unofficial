import {
  AppError,
  AppErrorCode,
  SafeLogger,
  TranslationProvider,
  TranslationRequest,
  TranslationResult
} from '@pkubbs/common_core';
import { UnauthenticatedHttpClient } from '@pkubbs/common_network';
import { AssetSecretStore, TranslationCacheEntry, TranslationCacheStore } from '@pkubbs/common_storage';

export const TRANSLATION_API_KEY_ALIAS: string = 'pkubbs_translation_api_key';

function fnv1aHashHex(input: string): string {
  let hash: number = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, '0');
}

function targetLanguageName(code: string): string {
  switch (code) {
    case 'en':
      return 'English';
    case 'ko':
      return 'Korean';
    case 'ja':
      return 'Japanese';
    case 'zh':
      return 'Simplified Chinese';
    default:
      return code;
  }
}

/**
 * Pluggable OpenAI-compatible content translation provider.
 * Strictly isolated from PKU BBS cookies via `UnauthenticatedHttpClient`.
 * Stores the user's API key exclusively inside `@kit.AssetStoreKit` via `AssetSecretStore`.
 */
export class OpenAiCompatibleTranslationProvider implements TranslationProvider {
  readonly id: string = 'openai_compatible';
  private readonly httpClient: UnauthenticatedHttpClient;
  private readonly cacheStore: TranslationCacheStore;
  private readonly assetStore: AssetSecretStore;
  private baseUrl: string = 'https://api.openai.com/v1';
  private model: string = 'gpt-4o-mini';
  private apiKeyPresent: boolean = false;

  constructor(
    httpClient: UnauthenticatedHttpClient,
    cacheStore: TranslationCacheStore,
    assetStore: AssetSecretStore
  ) {
    this.httpClient = httpClient;
    this.cacheStore = cacheStore;
    this.assetStore = assetStore;
  }

  isConfigured(): boolean {
    return this.apiKeyPresent &&
      this.baseUrl.toLowerCase().startsWith('https://') &&
      this.model.trim().length > 0;
  }

  getBaseUrl(): string {
    return this.baseUrl;
  }

  getModel(): string {
    return this.model;
  }

  async syncConfig(baseUrl: string, model: string): Promise<boolean> {
    const cleanBase: string = baseUrl.trim();
    const cleanModel: string = model.trim();
    if (cleanBase.length > 0) {
      this.baseUrl = cleanBase;
    }
    if (cleanModel.length > 0) {
      this.model = cleanModel;
    }
    this.apiKeyPresent = await this.assetStore.hasSecret(TRANSLATION_API_KEY_ALIAS);
    return this.isConfigured();
  }

  async saveApiKey(apiKey: string): Promise<boolean> {
    const saved: boolean = await this.assetStore.setSecret(TRANSLATION_API_KEY_ALIAS, apiKey);
    if (saved) {
      this.apiKeyPresent = true;
    }
    return saved;
  }

  async clearApiKey(): Promise<void> {
    await this.assetStore.deleteSecret(TRANSLATION_API_KEY_ALIAS);
    this.apiKeyPresent = false;
  }

  private buildEndpoint(): string {
    const trimmed: string = this.baseUrl.trim().replace(/\/+$/g, '');
    if (trimmed.toLowerCase().endsWith('/chat/completions')) {
      return trimmed;
    }
    return `${trimmed}/chat/completions`;
  }

  private buildCacheKey(targetLang: string, text: string): string {
    return `${targetLang}|${this.model}|${fnv1aHashHex(text)}|${text.length}`;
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

    const cacheKey: string = this.buildCacheKey(request.targetLang, sourceText);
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

    const apiKey: string = await this.assetStore.getSecret(TRANSLATION_API_KEY_ALIAS);
    if (apiKey.length === 0) {
      this.apiKeyPresent = false;
      throw new AppError(AppErrorCode.UNKNOWN, 'Translation API key is not configured');
    }

    const endpoint: string = this.buildEndpoint();
    if (!endpoint.toLowerCase().startsWith('https://')) {
      throw new AppError(AppErrorCode.HOST_NOT_ALLOWED, 'Translation endpoint must use HTTPS');
    }

    const systemMsg: Record<string, string> = {
      'role': 'system',
      'content': `Translate the user's forum post faithfully into ${targetLanguageName(request.targetLang)}. Preserve line breaks, formatting, and technical terms. Output only the translation.`
    };
    const userMsg: Record<string, string> = {
      'role': 'user',
      'content': sourceText
    };
    const payload: Record<string, Object> = {
      'model': this.model,
      'temperature': 0.2,
      'messages': [systemMsg, userMsg]
    };
    const headers: Record<string, string> = {
      'authorization': `Bearer ${apiKey}`
    };

    const respText: string = await this.httpClient.postJson(endpoint, JSON.stringify(payload), headers);
    let translated: string = '';
    try {
      const parsed: Record<string, Object | undefined> = JSON.parse(respText) as Record<string, Object | undefined>;
      const choices: Object | undefined = parsed['choices'];
      if (Array.isArray(choices) && choices.length > 0) {
        const first: Record<string, Object | undefined> = choices[0] as Record<string, Object | undefined>;
        const message: Object | undefined = first['message'];
        if (message !== undefined) {
          const msgObj: Record<string, Object | undefined> = message as Record<string, Object | undefined>;
          if (typeof msgObj['content'] === 'string') {
            translated = (msgObj['content'] as string).trim();
          }
        }
      }
    } catch (_err) {
      SafeLogger.warn('OpenAiCompatibleTranslationProvider failed to parse response');
    }
    if (translated.length === 0) {
      throw new AppError(AppErrorCode.UNKNOWN, 'Empty translation response');
    }
    await this.cacheStore.put(cacheKey, request.targetLang, translated, this.id);
    return {
      originalText: request.text,
      translatedText: translated,
      targetLang: request.targetLang,
      providerId: this.id,
      fromCache: false
    };
  }
}
