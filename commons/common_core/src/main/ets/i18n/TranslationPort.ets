export interface TranslationRequest {
  text: string;
  sourceLang: string;
  targetLang: string;
}

export interface TranslationResult {
  originalText: string;
  translatedText: string;
  targetLang: string;
  providerId: string;
  fromCache: boolean;
}

export interface TranslationProvider {
  readonly id: string;
  isConfigured(): boolean;
  translate(request: TranslationRequest): Promise<TranslationResult>;
}

export class NoOpTranslationProvider implements TranslationProvider {
  readonly id: string = 'none';

  isConfigured(): boolean {
    return false;
  }

  async translate(request: TranslationRequest): Promise<TranslationResult> {
    return {
      originalText: request.text,
      translatedText: request.text,
      targetLang: request.targetLang,
      providerId: this.id,
      fromCache: false
    };
  }
}
