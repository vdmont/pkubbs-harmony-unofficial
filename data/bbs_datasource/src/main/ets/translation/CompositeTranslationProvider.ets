import {
  TranslationProvider,
  TranslationProviderKind,
  TranslationRequest,
  TranslationResult
} from '@pkubbs/common_core';
import { MyMemoryTranslationProvider } from './MyMemoryTranslationProvider';
import { OpenAiCompatibleTranslationProvider } from './OpenAiCompatibleTranslationProvider';

/**
 * Switches transparently between the built-in free online translator (MyMemory, zero key)
 * and the user's optional OpenAI-compatible API endpoint.
 */
export class CompositeTranslationProvider implements TranslationProvider {
  private readonly freeProvider: MyMemoryTranslationProvider;
  private readonly openAiProvider: OpenAiCompatibleTranslationProvider;
  private activeKind: TranslationProviderKind = TranslationProviderKind.FREE_ONLINE;

  constructor(
    freeProvider: MyMemoryTranslationProvider,
    openAiProvider: OpenAiCompatibleTranslationProvider
  ) {
    this.freeProvider = freeProvider;
    this.openAiProvider = openAiProvider;
  }

  get id(): string {
    return this.activeKind === TranslationProviderKind.OPENAI_COMPATIBLE
      ? this.openAiProvider.id
      : this.freeProvider.id;
  }

  setActiveKind(kind: TranslationProviderKind): void {
    this.activeKind = kind;
  }

  getActiveKind(): TranslationProviderKind {
    return this.activeKind;
  }

  isConfigured(): boolean {
    if (this.activeKind === TranslationProviderKind.OPENAI_COMPATIBLE) {
      return this.openAiProvider.isConfigured();
    }
    return this.freeProvider.isConfigured();
  }

  async translate(request: TranslationRequest): Promise<TranslationResult> {
    if (this.activeKind === TranslationProviderKind.OPENAI_COMPATIBLE) {
      return this.openAiProvider.translate(request);
    }
    return this.freeProvider.translate(request);
  }
}
