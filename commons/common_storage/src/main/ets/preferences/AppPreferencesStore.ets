import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  AppLanguage,
  BoardFeedMode,
  BoardSortMode,
  FontScaleLevel,
  ImageLoadPolicy,
  SafeLogger,
  ThemeMode,
  ThreadLayoutMode,
  TranslationProviderKind
} from '@pkubbs/common_core';

const PREFS_NAME: string = 'pkubbs_app_prefs';
const KEY_DISCLAIMER_VERSION: string = 'disclaimer_accepted_version';
const KEY_THEME_MODE: string = 'theme_mode';
const KEY_FONT_SCALE: string = 'font_scale_level';
const KEY_IMAGE_POLICY: string = 'image_load_policy';
const KEY_THREAD_LAYOUT: string = 'thread_layout_mode';
const KEY_BOARD_SORT_MODE: string = 'board_sort_mode';
const KEY_BOARD_FEED_MODE: string = 'board_feed_mode';
const KEY_THREAD_FEED_MODE: string = 'thread_feed_mode';
const KEY_HAD_VERIFIED_SESSION: string = 'had_verified_session';
const KEY_APP_LANGUAGE: string = 'app_language';
const KEY_TRANS_ENABLED: string = 'translation_enabled';
const KEY_TRANS_BASE_URL: string = 'translation_base_url';
const KEY_TRANS_MODEL: string = 'translation_model';
const KEY_TRANS_TARGET_LANG: string = 'translation_target_lang';
const KEY_TRANS_PROVIDER_KIND: string = 'translation_provider_kind';

const DEFAULT_TRANS_BASE_URL: string = 'https://api.openai.com/v1';
const DEFAULT_TRANS_MODEL: string = 'gpt-4o-mini';
const DEFAULT_TRANS_TARGET_LANG: string = 'en';

export class AppPreferencesStore {
  private prefs: preferences.Preferences | null = null;

  /**
   * Always pass ApplicationContext (not UIAbilityContext) to avoid memory leaks.
   */
  async init(context: common.Context): Promise<void> {
    if (this.prefs !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.prefs = await preferences.getPreferences(appContext, PREFS_NAME);
      SafeLogger.info('AppPreferencesStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`AppPreferencesStore init failed: code=${bizErr.code}`);
    }
  }

  getDisclaimerAcceptedVersion(): number {
    if (this.prefs === null) {
      return 0;
    }
    try {
      const value: preferences.ValueType = this.prefs.getSync(KEY_DISCLAIMER_VERSION, 0);
      return typeof value === 'number' ? value : 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read disclaimer version failed: code=${bizErr.code}`);
      return 0;
    }
  }

  async setDisclaimerAcceptedVersion(version: number): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_DISCLAIMER_VERSION, version);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save disclaimer version failed: code=${bizErr.code}`);
    }
  }

  getThemeMode(): ThemeMode {
    if (this.prefs === null) {
      return ThemeMode.SYSTEM;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_THEME_MODE, ThemeMode.SYSTEM);
      if (raw === ThemeMode.LIGHT) {
        return ThemeMode.LIGHT;
      }
      if (raw === ThemeMode.DARK) {
        return ThemeMode.DARK;
      }
      return ThemeMode.SYSTEM;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read theme mode failed: code=${bizErr.code}`);
      return ThemeMode.SYSTEM;
    }
  }

  async setThemeMode(mode: ThemeMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_THEME_MODE, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save theme mode failed: code=${bizErr.code}`);
    }
  }

  getFontScaleLevel(): FontScaleLevel {
    if (this.prefs === null) {
      return FontScaleLevel.DEFAULT;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_FONT_SCALE, FontScaleLevel.DEFAULT);
      if (raw === FontScaleLevel.SMALL) {
        return FontScaleLevel.SMALL;
      }
      if (raw === FontScaleLevel.LARGE) {
        return FontScaleLevel.LARGE;
      }
      if (raw === FontScaleLevel.XLARGE) {
        return FontScaleLevel.XLARGE;
      }
      return FontScaleLevel.DEFAULT;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read font scale failed: code=${bizErr.code}`);
      return FontScaleLevel.DEFAULT;
    }
  }

  async setFontScaleLevel(level: FontScaleLevel): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_FONT_SCALE, level);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save font scale failed: code=${bizErr.code}`);
    }
  }

  getImageLoadPolicy(): ImageLoadPolicy {
    if (this.prefs === null) {
      return ImageLoadPolicy.ALWAYS;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_IMAGE_POLICY, ImageLoadPolicy.ALWAYS);
      if (raw === ImageLoadPolicy.WIFI_ONLY) {
        return ImageLoadPolicy.WIFI_ONLY;
      }
      if (raw === ImageLoadPolicy.MANUAL) {
        return ImageLoadPolicy.MANUAL;
      }
      return ImageLoadPolicy.ALWAYS;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read image policy failed: code=${bizErr.code}`);
      return ImageLoadPolicy.ALWAYS;
    }
  }

  async setImageLoadPolicy(policy: ImageLoadPolicy): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_IMAGE_POLICY, policy);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save image policy failed: code=${bizErr.code}`);
    }
  }

  getThreadLayoutMode(): ThreadLayoutMode {
    if (this.prefs === null) {
      return ThreadLayoutMode.FLAT;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_THREAD_LAYOUT, ThreadLayoutMode.FLAT);
      if (raw === ThreadLayoutMode.TREE) {
        return ThreadLayoutMode.TREE;
      }
      return ThreadLayoutMode.FLAT;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read thread layout mode failed: code=${bizErr.code}`);
      return ThreadLayoutMode.FLAT;
    }
  }

  async setThreadLayoutMode(mode: ThreadLayoutMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_THREAD_LAYOUT, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save thread layout mode failed: code=${bizErr.code}`);
    }
  }

  getBoardSortMode(): BoardSortMode {
    if (this.prefs === null) {
      return BoardSortMode.TIME;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_BOARD_SORT_MODE, BoardSortMode.TIME);
      if (raw === BoardSortMode.HOT) {
        return BoardSortMode.HOT;
      }
      return BoardSortMode.TIME;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read board sort mode failed: code=${bizErr.code}`);
      return BoardSortMode.TIME;
    }
  }

  async setBoardSortMode(mode: BoardSortMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_BOARD_SORT_MODE, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save board sort mode failed: code=${bizErr.code}`);
    }
  }

  getBoardFeedMode(): BoardFeedMode {
    if (this.prefs === null) {
      return BoardFeedMode.CONTINUOUS;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_BOARD_FEED_MODE, BoardFeedMode.CONTINUOUS);
      if (raw === BoardFeedMode.PAGED) {
        return BoardFeedMode.PAGED;
      }
      return BoardFeedMode.CONTINUOUS;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read board feed mode failed: code=${bizErr.code}`);
      return BoardFeedMode.CONTINUOUS;
    }
  }

  async setBoardFeedMode(mode: BoardFeedMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_BOARD_FEED_MODE, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save board feed mode failed: code=${bizErr.code}`);
    }
  }

  getThreadFeedMode(): BoardFeedMode {
    if (this.prefs === null) {
      return BoardFeedMode.CONTINUOUS;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_THREAD_FEED_MODE, BoardFeedMode.CONTINUOUS);
      if (raw === BoardFeedMode.PAGED) {
        return BoardFeedMode.PAGED;
      }
      return BoardFeedMode.CONTINUOUS;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read thread feed mode failed: code=${bizErr.code}`);
      return BoardFeedMode.CONTINUOUS;
    }
  }

  async setThreadFeedMode(mode: BoardFeedMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_THREAD_FEED_MODE, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save thread feed mode failed: code=${bizErr.code}`);
    }
  }

  getHadVerifiedSession(): boolean {
    if (this.prefs === null) {
      return false;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_HAD_VERIFIED_SESSION, false);
      return raw === true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read hadVerifiedSession failed: code=${bizErr.code}`);
      return false;
    }
  }

  async setHadVerifiedSession(verified: boolean): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_HAD_VERIFIED_SESSION, verified);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save hadVerifiedSession failed: code=${bizErr.code}`);
    }
  }

  getAppLanguage(): AppLanguage {
    if (this.prefs === null) {
      return AppLanguage.SYSTEM;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_APP_LANGUAGE, AppLanguage.SYSTEM);
      if (raw === AppLanguage.ZH_CN) {
        return AppLanguage.ZH_CN;
      }
      if (raw === AppLanguage.EN_US) {
        return AppLanguage.EN_US;
      }
      if (raw === AppLanguage.KO_KR) {
        return AppLanguage.KO_KR;
      }
      if (raw === AppLanguage.JA_JP) {
        return AppLanguage.JA_JP;
      }
      return AppLanguage.SYSTEM;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read app language failed: code=${bizErr.code}`);
      return AppLanguage.SYSTEM;
    }
  }

  async setAppLanguage(lang: AppLanguage): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_APP_LANGUAGE, lang);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save app language failed: code=${bizErr.code}`);
    }
  }

  getTranslationEnabled(): boolean {
    if (this.prefs === null) {
      return false;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_TRANS_ENABLED, false);
      return raw === true;
    } catch (_err) {
      return false;
    }
  }

  async setTranslationEnabled(enabled: boolean): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_TRANS_ENABLED, enabled);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save translationEnabled failed: code=${bizErr.code}`);
    }
  }

  getTranslationBaseUrl(): string {
    if (this.prefs === null) {
      return DEFAULT_TRANS_BASE_URL;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_TRANS_BASE_URL, DEFAULT_TRANS_BASE_URL);
      return typeof raw === 'string' && raw.trim().length > 0 ? raw.trim() : DEFAULT_TRANS_BASE_URL;
    } catch (_err) {
      return DEFAULT_TRANS_BASE_URL;
    }
  }

  async setTranslationBaseUrl(url: string): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      const clean: string = url.trim().length > 0 ? url.trim() : DEFAULT_TRANS_BASE_URL;
      this.prefs.putSync(KEY_TRANS_BASE_URL, clean);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save translationBaseUrl failed: code=${bizErr.code}`);
    }
  }

  getTranslationModel(): string {
    if (this.prefs === null) {
      return DEFAULT_TRANS_MODEL;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_TRANS_MODEL, DEFAULT_TRANS_MODEL);
      return typeof raw === 'string' && raw.trim().length > 0 ? raw.trim() : DEFAULT_TRANS_MODEL;
    } catch (_err) {
      return DEFAULT_TRANS_MODEL;
    }
  }

  async setTranslationModel(model: string): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      const clean: string = model.trim().length > 0 ? model.trim() : DEFAULT_TRANS_MODEL;
      this.prefs.putSync(KEY_TRANS_MODEL, clean);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save translationModel failed: code=${bizErr.code}`);
    }
  }

  getTranslationTargetLang(): string {
    if (this.prefs === null) {
      return DEFAULT_TRANS_TARGET_LANG;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_TRANS_TARGET_LANG, DEFAULT_TRANS_TARGET_LANG);
      return typeof raw === 'string' && raw.trim().length > 0 ? raw.trim() : DEFAULT_TRANS_TARGET_LANG;
    } catch (_err) {
      return DEFAULT_TRANS_TARGET_LANG;
    }
  }

  async setTranslationTargetLang(lang: string): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      const clean: string = lang.trim().length > 0 ? lang.trim() : DEFAULT_TRANS_TARGET_LANG;
      this.prefs.putSync(KEY_TRANS_TARGET_LANG, clean);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save translationTargetLang failed: code=${bizErr.code}`);
    }
  }

  getTranslationProviderKind(): TranslationProviderKind {
    if (this.prefs === null) {
      return TranslationProviderKind.FREE_ONLINE;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_TRANS_PROVIDER_KIND, TranslationProviderKind.FREE_ONLINE);
      if (raw === TranslationProviderKind.OPENAI_COMPATIBLE) {
        return TranslationProviderKind.OPENAI_COMPATIBLE;
      }
      return TranslationProviderKind.FREE_ONLINE;
    } catch (_err) {
      return TranslationProviderKind.FREE_ONLINE;
    }
  }

  async setTranslationProviderKind(kind: TranslationProviderKind): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_TRANS_PROVIDER_KIND, kind);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save translationProviderKind failed: code=${bizErr.code}`);
    }
  }
}
