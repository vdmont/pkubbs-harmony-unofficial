import { APP_STORAGE_FAVORITES_VERSION, NoOpTranslationProvider, TranslationProvider } from '@pkubbs/common_core';
import { BbsHttpClient, SessionCookieManager, UnauthenticatedHttpClient } from '@pkubbs/common_network';
import { AppPreferencesStore, FavoritesStore, ReadCacheStore } from '@pkubbs/common_storage';
import { PkuBbsRepository } from '@pkubbs/bbs_datasource';

export class AppServices {
  static readonly preferencesStore: AppPreferencesStore = new AppPreferencesStore();
  static readonly favoritesStore: FavoritesStore = new FavoritesStore();
  static readonly readCacheStore: ReadCacheStore = new ReadCacheStore();
  static readonly cookieManager: SessionCookieManager = new SessionCookieManager();
  static readonly bbsHttpClient: BbsHttpClient = new BbsHttpClient(AppServices.cookieManager);
  static readonly bbsRepository: PkuBbsRepository =
    new PkuBbsRepository(AppServices.bbsHttpClient, AppServices.cookieManager, AppServices.readCacheStore);
  static readonly unauthenticatedHttpClient: UnauthenticatedHttpClient = new UnauthenticatedHttpClient();
  static readonly translationProvider: TranslationProvider = new NoOpTranslationProvider();
  static navTrail: string[] = [];

  static recordNavHop(sanitizedUrl: string): void {
    if (sanitizedUrl.length === 0) {
      return;
    }
    const len: number = AppServices.navTrail.length;
    if (len > 0 && AppServices.navTrail[len - 1] === sanitizedUrl) {
      return;
    }
    AppServices.navTrail.push(sanitizedUrl);
    if (AppServices.navTrail.length > 20) {
      AppServices.navTrail.shift();
    }
  }

  static clearNavTrail(): void {
    AppServices.navTrail = [];
  }

  static bumpFavoritesVersion(): void {
    const current: number = AppStorage.get<number>(APP_STORAGE_FAVORITES_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_FAVORITES_VERSION, current + 1);
  }

  static async clearReadCache(): Promise<void> {
    await AppServices.bbsRepository.clearAllCaches();
  }

  static dispose(): void {
    AppServices.bbsHttpClient.close();
    AppServices.unauthenticatedHttpClient.close();
  }
}
