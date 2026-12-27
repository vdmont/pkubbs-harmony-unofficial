import {
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_FAVORITES_VERSION,
  APP_STORAGE_FEED_REFRESH_VERSION,
  APP_STORAGE_HISTORY_VERSION,
  APP_STORAGE_OFFLINE_VERSION,
  APP_STORAGE_PROFILE_VERSION,
  APP_STORAGE_UNREAD_COUNT,
  TranslationProvider,
  UserProfileSummary
} from '@pkubbs/common_core';
import { BbsHttpClient, SessionCookieManager, UnauthenticatedHttpClient } from '@pkubbs/common_network';
import {
  AppPreferencesStore,
  AssetSecretStore,
  DraftsStore,
  FavoritesStore,
  OfflineMediaStore,
  OfflineThreadsStore,
  ReadCacheStore,
  ReadingHistoryStore,
  TranslationCacheStore
} from '@pkubbs/common_storage';
import {
  BoardLocaleService,
  CompositeTranslationProvider,
  MyMemoryTranslationProvider,
  OpenAiCompatibleTranslationProvider,
  PkuBbsRepository
} from '@pkubbs/bbs_datasource';

export class AppServices {
  static readonly preferencesStore: AppPreferencesStore = new AppPreferencesStore();
  static readonly favoritesStore: FavoritesStore = new FavoritesStore();
  static readonly readCacheStore: ReadCacheStore = new ReadCacheStore();
  static readonly draftsStore: DraftsStore = new DraftsStore();
  static readonly offlineThreadsStore: OfflineThreadsStore = new OfflineThreadsStore();
  static readonly readingHistoryStore: ReadingHistoryStore = new ReadingHistoryStore();
  static readonly offlineMediaStore: OfflineMediaStore = new OfflineMediaStore();
  static readonly assetSecretStore: AssetSecretStore = new AssetSecretStore();
  static readonly translationCacheStore: TranslationCacheStore = new TranslationCacheStore();
  static readonly cookieManager: SessionCookieManager = new SessionCookieManager();
  static readonly bbsHttpClient: BbsHttpClient = new BbsHttpClient(AppServices.cookieManager);
  static readonly bbsRepository: PkuBbsRepository =
    new PkuBbsRepository(AppServices.bbsHttpClient, AppServices.cookieManager, AppServices.readCacheStore);
  static readonly unauthenticatedHttpClient: UnauthenticatedHttpClient = new UnauthenticatedHttpClient();
  static readonly myMemoryTranslationProvider: MyMemoryTranslationProvider =
    new MyMemoryTranslationProvider(AppServices.unauthenticatedHttpClient, AppServices.translationCacheStore);
  static readonly openAiTranslationProvider: OpenAiCompatibleTranslationProvider =
    new OpenAiCompatibleTranslationProvider(
      AppServices.unauthenticatedHttpClient,
      AppServices.translationCacheStore,
      AppServices.assetSecretStore
    );
  static readonly compositeTranslationProvider: CompositeTranslationProvider =
    new CompositeTranslationProvider(
      AppServices.myMemoryTranslationProvider,
      AppServices.openAiTranslationProvider
    );
  static readonly translationProvider: TranslationProvider = AppServices.compositeTranslationProvider;
  static readonly boardLocaleService: BoardLocaleService =
    new BoardLocaleService(AppServices.translationCacheStore, AppServices.myMemoryTranslationProvider);
  static currentUserProfile: UserProfileSummary | null = null;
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

  static bumpFeedRefreshVersion(): void {
    const current: number = AppStorage.get<number>(APP_STORAGE_FEED_REFRESH_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_FEED_REFRESH_VERSION, current + 1);
  }

  static bumpBoardLocaleVersion(): void {
    const current: number = AppStorage.get<number>(APP_STORAGE_BOARD_LOCALE_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_BOARD_LOCALE_VERSION, current + 1);
  }

  static bumpOfflineVersion(): void {
    const current: number = AppStorage.get<number>(APP_STORAGE_OFFLINE_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_OFFLINE_VERSION, current + 1);
  }

  static bumpHistoryVersion(): void {
    const current: number = AppStorage.get<number>(APP_STORAGE_HISTORY_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_HISTORY_VERSION, current + 1);
  }

  static setUserProfile(profile: UserProfileSummary | null): void {
    AppServices.currentUserProfile = profile;
    const current: number = AppStorage.get<number>(APP_STORAGE_PROFILE_VERSION) ?? 0;
    AppStorage.setOrCreate(APP_STORAGE_PROFILE_VERSION, current + 1);
    if (profile !== null) {
      AppStorage.setOrCreate(APP_STORAGE_UNREAD_COUNT, Math.max(0, profile.unreadCount));
    } else {
      AppStorage.setOrCreate(APP_STORAGE_UNREAD_COUNT, 0);
    }
  }

  static setUnreadCount(count: number): void {
    AppStorage.setOrCreate(APP_STORAGE_UNREAD_COUNT, Math.max(0, count));
  }

  static async clearReadCache(): Promise<void> {
    await AppServices.bbsRepository.clearAllCaches();
  }

  static dispose(): void {
    AppServices.bbsHttpClient.close();
    AppServices.unauthenticatedHttpClient.close();
  }
}
