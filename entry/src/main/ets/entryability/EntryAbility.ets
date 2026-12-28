import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { i18n } from '@kit.LocalizationKit';
import { display, window } from '@kit.ArkUI';
import {
  APP_STORAGE_APP_LANGUAGE,
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_FEED,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BOARD_SORT,
  APP_STORAGE_BOOTSTRAP_READY,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_DISCLAIMER_VERSION,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FAVORITES_VERSION,
  APP_STORAGE_FEED_REFRESH_VERSION,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_HISTORY_VERSION,
  APP_STORAGE_IMAGE_POLICY,
  APP_STORAGE_IS_DARK_MODE,
  APP_STORAGE_NAV_DEPTH,
  APP_STORAGE_OFFLINE_VERSION,
  APP_STORAGE_PENDING_DEEP_LINK,
  APP_STORAGE_PROFILE_VERSION,
  APP_STORAGE_THREAD_FEED,
  APP_STORAGE_THREAD_LAYOUT,
  APP_STORAGE_THEME_MODE,
  APP_STORAGE_TRANSLATION_CONFIGURED,
  APP_STORAGE_TRANSLATION_ENABLED,
  APP_STORAGE_TRANSLATION_PROVIDER,
  APP_STORAGE_TRANSLATION_TARGET,
  APP_STORAGE_UNREAD_COUNT,
  AppLanguage,
  AppLocaleHelper,
  AuthState,
  BoardFeedMode,
  BoardSortMode,
  BreakpointHelper,
  BreakpointType,
  DeepLinkParser,
  DeepLinkTarget,
  FontScaleLevel,
  ImageLoadPolicy,
  SafeLogger,
  SessionStatus,
  ThemeMode,
  ThreadLayoutMode,
  TranslationProviderKind,
  UserProfileSummary
} from '@pkubbs/common_core';
import { VerifySessionOutcome } from '@pkubbs/common_network';
import { AppServices } from '../services/AppServices';

function toColorMode(mode: ThemeMode): ConfigurationConstant.ColorMode {
  if (mode === ThemeMode.LIGHT) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  }
  if (mode === ThemeMode.DARK) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
}

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    SafeLogger.info('EntryAbility onCreate');
    // Hold launch splash gate until preferences and session check complete (prevents login flash)
    AppStorage.setOrCreate(APP_STORAGE_BOOTSTRAP_READY, false);
    AppStorage.setOrCreate(APP_STORAGE_UNREAD_COUNT, 0);
    AppStorage.setOrCreate(APP_STORAGE_PROFILE_VERSION, 0);
    AppStorage.setOrCreate(APP_STORAGE_OFFLINE_VERSION, 0);
    AppStorage.setOrCreate(APP_STORAGE_HISTORY_VERSION, 0);
    AppStorage.setOrCreate(APP_STORAGE_PENDING_DEEP_LINK, '');
    AppStorage.setOrCreate(APP_STORAGE_NAV_DEPTH, 0);
    AppStorage.setOrCreate('pkubbs_config_version', 0);
    this.captureDeepLink(want);
    try {
      webview.WebviewController.initializeWebEngine();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`WebEngine init warning: code=${bizErr.code}`);
    }
    this.bootstrapPreferencesAndSession();
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.captureDeepLink(want);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const current: number = AppStorage.get<number>('pkubbs_config_version') ?? 0;
    AppStorage.setOrCreate('pkubbs_config_version', current + 1);
    const themeMode: ThemeMode = AppStorage.get<ThemeMode>(APP_STORAGE_THEME_MODE) ?? ThemeMode.SYSTEM;
    const isDark: boolean = themeMode === ThemeMode.DARK ||
      (themeMode === ThemeMode.SYSTEM && newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    AppStorage.setOrCreate(APP_STORAGE_IS_DARK_MODE, isDark);
  }

  private captureDeepLink(want: Want): void {
    const rawUri: string = want?.uri ?? '';
    if (rawUri.length > 0) {
      const target: DeepLinkTarget | null = DeepLinkParser.parse(rawUri);
      if (target !== null) {
        AppStorage.setOrCreate(APP_STORAGE_PENDING_DEEP_LINK, JSON.stringify(target));
        SafeLogger.info(`Deep link queued: kind=${target.kind}`);
        return;
      }
    }
    const wantParams: Record<string, Object> = (want?.parameters ?? {}) as Record<string, Object>;
    const rawWidgetParams: string = typeof wantParams['params'] === 'string' ? (wantParams['params'] as string) : '';
    if (rawWidgetParams.length > 0) {
      try {
        const parsed = JSON.parse(rawWidgetParams) as Record<string, Object>;
        const detailPath: string = typeof parsed['widgetDetailPath'] === 'string'
          ? (parsed['widgetDetailPath'] as string)
          : '';
        if (detailPath.length > 0) {
          const target: DeepLinkTarget | null = DeepLinkParser.parse(`https://bbs.pku.edu.cn${detailPath}`);
          if (target !== null) {
            const titleHint: string = typeof parsed['widgetTitle'] === 'string'
              ? (parsed['widgetTitle'] as string)
              : '';
            const queued: DeepLinkTarget = {
              kind: target.kind,
              path: target.path,
              slug: target.slug,
              titleHint: titleHint
            };
            AppStorage.setOrCreate(APP_STORAGE_PENDING_DEEP_LINK, JSON.stringify(queued));
            SafeLogger.info(`Widget deep link queued: kind=${target.kind}`);
          }
        }
      } catch (err) {
        SafeLogger.warn(`Widget deep link parse warning: ${String(err)}`);
      }
    }
  }

  private async bootstrapPreferencesAndSession(): Promise<void> {
    try {
      await AppServices.preferencesStore.init(this.context.getApplicationContext());
      await AppServices.favoritesStore.init(this.context.getApplicationContext());
      await AppServices.readCacheStore.init(this.context.getApplicationContext());
      await AppServices.draftsStore.init(this.context.getApplicationContext());
      await AppServices.offlineThreadsStore.init(this.context.getApplicationContext());
      await AppServices.readingHistoryStore.init(this.context.getApplicationContext());
      await AppServices.offlineMediaStore.init(this.context.getApplicationContext());
      await AppServices.translationCacheStore.init(this.context.getApplicationContext());
      AppStorage.setOrCreate(APP_STORAGE_FAVORITES_VERSION, 0);
      AppStorage.setOrCreate(APP_STORAGE_FEED_REFRESH_VERSION, 0);
      const acceptedVersion: number = AppServices.preferencesStore.getDisclaimerAcceptedVersion();
      const themeMode: ThemeMode = AppServices.preferencesStore.getThemeMode();
      const fontScale: FontScaleLevel = AppServices.preferencesStore.getFontScaleLevel();
      const imagePolicy: ImageLoadPolicy = AppServices.preferencesStore.getImageLoadPolicy();
      const threadLayout: ThreadLayoutMode = AppServices.preferencesStore.getThreadLayoutMode();
      const boardSort: BoardSortMode = AppServices.preferencesStore.getBoardSortMode();
      const boardFeed: BoardFeedMode = AppServices.preferencesStore.getBoardFeedMode();
      const threadFeed: BoardFeedMode = AppServices.preferencesStore.getThreadFeedMode();
      const appLang: AppLanguage = AppServices.preferencesStore.getAppLanguage();
      const transEnabled: boolean = AppServices.preferencesStore.getTranslationEnabled();
      const transProviderKind: TranslationProviderKind = AppServices.preferencesStore.getTranslationProviderKind();
      const transBaseUrl: string = AppServices.preferencesStore.getTranslationBaseUrl();
      const transModel: string = AppServices.preferencesStore.getTranslationModel();
      const transTarget: string = AppServices.preferencesStore.getTranslationTargetLang();

      // Always push either explicit tag or 'default' so OS clears stale overrides on cold start
      try {
        i18n.System.setAppPreferredLanguage(appLang === AppLanguage.SYSTEM ? 'default' : appLang);
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`setAppPreferredLanguage warning: code=${bizErr.code}`);
      }

      let effectiveLang: string = AppLocaleHelper.normalizeLangCode(appLang);
      if (appLang === AppLanguage.SYSTEM) {
        try {
          effectiveLang = AppLocaleHelper.normalizeLangCode(i18n.System.getSystemLanguage());
        } catch (_err) {
          effectiveLang = 'zh';
        }
      }

      AppStorage.setOrCreate(APP_STORAGE_DISCLAIMER_VERSION, acceptedVersion);
      AppStorage.setOrCreate(APP_STORAGE_THEME_MODE, themeMode);
      AppStorage.setOrCreate(APP_STORAGE_FONT_SCALE, fontScale);
      AppStorage.setOrCreate(APP_STORAGE_IMAGE_POLICY, imagePolicy);
      AppStorage.setOrCreate(APP_STORAGE_THREAD_LAYOUT, threadLayout);
      AppStorage.setOrCreate(APP_STORAGE_BOARD_SORT, boardSort);
      AppStorage.setOrCreate(APP_STORAGE_BOARD_FEED, boardFeed);
      AppStorage.setOrCreate(APP_STORAGE_THREAD_FEED, threadFeed);
      const sysColorMode: ConfigurationConstant.ColorMode | undefined = this.context.config?.colorMode;
      const initialDark: boolean = themeMode === ThemeMode.DARK ||
        (themeMode === ThemeMode.SYSTEM && sysColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      AppStorage.setOrCreate(APP_STORAGE_IS_DARK_MODE, initialDark);
      AppStorage.setOrCreate(APP_STORAGE_APP_LANGUAGE, appLang);
      AppStorage.setOrCreate(APP_STORAGE_EFFECTIVE_LANG, effectiveLang);
      AppStorage.setOrCreate(APP_STORAGE_BOARD_LOCALE_VERSION, 0);
      AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_PROVIDER, transProviderKind);
      AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_ENABLED, transEnabled);
      AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_TARGET, transTarget);

      AppServices.boardLocaleService.setOnUpdated(() => {
        AppServices.bumpBoardLocaleVersion();
      });
      await AppServices.boardLocaleService.hydrateFromCache(effectiveLang);

      AppServices.compositeTranslationProvider.setActiveKind(transProviderKind);
      await AppServices.openAiTranslationProvider.syncConfig(transBaseUrl, transModel);
      AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_CONFIGURED, AppServices.compositeTranslationProvider.isConfigured());

      try {
        this.context.getApplicationContext().setColorMode(toColorMode(themeMode));
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`setColorMode failed: code=${bizErr.code}`);
      }

      const session: SessionStatus = AppServices.cookieManager.syncFromWebView();
      AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, session.state);
      if (session.cookieCount > 0) {
        const outcome: VerifySessionOutcome = await AppServices.bbsHttpClient.verifyAuthenticatedHome();
        if (outcome === 'authenticated') {
          AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.AUTHENTICATED);
          await AppServices.preferencesStore.setHadVerifiedSession(true);
          const homeHtml: string = AppServices.bbsHttpClient.peekPrefetchedHomeHtml();
          if (homeHtml.length > 0) {
            const profile: UserProfileSummary | null = AppServices.bbsRepository.parseProfileFromHtml(homeHtml);
            if (profile !== null) {
              AppServices.setUserProfile(profile);
            }
          }
        } else if (outcome === 'unauthenticated') {
          AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
          await AppServices.preferencesStore.setHadVerifiedSession(false);
          AppServices.setUserProfile(null);
        } else {
          // Offline / transient network error: resume into cached shell if previously verified
          if (AppServices.preferencesStore.getHadVerifiedSession()) {
            AppServices.cookieManager.markAuthenticated();
            AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.AUTHENTICATED);
            const cachedProfile = await AppServices.bbsRepository.getCachedUserProfile();
            if (cachedProfile !== null) {
              AppServices.setUserProfile(cachedProfile.data);
            }
          } else {
            AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
          }
        }
      } else {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
        await AppServices.preferencesStore.setHadVerifiedSession(false);
        AppServices.setUserProfile(null);
      }
    } catch (err) {
      SafeLogger.warn(`bootstrapPreferencesAndSession error: ${String(err)}`);
    } finally {
      AppStorage.setOrCreate(APP_STORAGE_BOOTSTRAP_READY, true);
    }
  }

  private updateBreakpointFromPx(widthPx: number): void {
    try {
      let widthVp: number = 0;
      if (this.mainWindow !== null) {
        try {
          widthVp = this.mainWindow.getUIContext().px2vp(widthPx);
        } catch (_uiCtxErr) {
          widthVp = 0;
        }
      }
      if (widthVp <= 0) {
        const density: number = display.getDefaultDisplaySync().densityPixels;
        widthVp = density > 0 ? widthPx / density : widthPx;
      }
      const bp: BreakpointType = BreakpointHelper.fromWidthVp(widthVp);
      AppStorage.setOrCreate(APP_STORAGE_BREAKPOINT, bp);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Breakpoint update failed: code=${bizErr.code}`);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    SafeLogger.info('EntryAbility onWindowStageCreate');
    AppStorage.setOrCreate(APP_STORAGE_BREAKPOINT, BreakpointType.SM);

    try {
      const win: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = win;
      this.updateBreakpointFromPx(win.getWindowProperties().windowRect.width);
      win.on('windowSizeChange', (newSize: window.Size) => {
        this.updateBreakpointFromPx(newSize.width);
      });
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Window size listener setup failed: code=${bizErr.code}`);
    }

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        SafeLogger.error(`Failed to load Index: code=${err.code}`);
        return;
      }
      SafeLogger.info('Loaded pages/Index');
    });
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('windowSizeChange');
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`windowSizeChange detach warning: code=${bizErr.code}`);
      }
      this.mainWindow = null;
    }
  }

  onDestroy(): void {
    AppServices.dispose();
    SafeLogger.info('EntryAbility onDestroy');
  }
}
