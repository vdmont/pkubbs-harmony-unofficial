import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { i18n } from '@kit.LocalizationKit';
import {
  APP_STORAGE_APP_LANGUAGE,
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_IMAGE_POLICY,
  APP_STORAGE_IS_DARK_MODE,
  APP_STORAGE_PROFILE_VERSION,
  APP_STORAGE_THEME_MODE,
  APP_STORAGE_THREAD_FEED,
  APP_STORAGE_TRANSLATION_CONFIGURED,
  APP_STORAGE_TRANSLATION_ENABLED,
  APP_STORAGE_TRANSLATION_PROVIDER,
  APP_STORAGE_TRANSLATION_TARGET,
  APP_STORAGE_UNREAD_COUNT,
  AppLanguage,
  AppLocaleHelper,
  AuthState,
  BoardFeedMode,
  BreakpointHelper,
  BreakpointType,
  FontScaleLevel,
  ImageLoadPolicy,
  SafeLogger,
  ThemeMode,
  TranslationProviderKind,
  UserProfileSummary
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';
import { TopTenWidgetSnapshotStore } from '../services/TopTenWidgetSnapshotStore';
import { AvatarImageView } from './AvatarImageView';

@Component
export struct SettingsView {
  @StorageProp(APP_STORAGE_AUTH_STATE) authState: AuthState = AuthState.UNAUTHENTICATED;
  @StorageProp(APP_STORAGE_THEME_MODE) themeMode: ThemeMode = ThemeMode.SYSTEM;
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_IMAGE_POLICY) imagePolicy: ImageLoadPolicy = ImageLoadPolicy.ALWAYS;
  @StorageProp(APP_STORAGE_THREAD_FEED) threadFeedMode: BoardFeedMode = BoardFeedMode.CONTINUOUS;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_UNREAD_COUNT) unreadCount: number = 0;
  @StorageProp(APP_STORAGE_PROFILE_VERSION) @Watch('syncProfileState') profileVersion: number = 0;
  @StorageProp(APP_STORAGE_APP_LANGUAGE) appLanguage: AppLanguage = AppLanguage.SYSTEM;
  @StorageProp(APP_STORAGE_TRANSLATION_PROVIDER) translationProviderKind: TranslationProviderKind = TranslationProviderKind.FREE_ONLINE;
  @StorageProp(APP_STORAGE_TRANSLATION_ENABLED) translationEnabled: boolean = false;
  @StorageProp(APP_STORAGE_TRANSLATION_CONFIGURED) translationConfigured: boolean = false;
  @StorageProp(APP_STORAGE_TRANSLATION_TARGET) translationTarget: string = 'en';
  @State userProfile: UserProfileSummary | null = null;
  @State cachedEntryCount: number = 0;
  @State cacheFeedback: ResourceStr | string = '';
  @State transBaseUrlInput: string = 'https://api.openai.com/v1';
  @State transModelInput: string = 'gpt-4o-mini';
  @State transApiKeyInput: string = '';
  @State transFeedback: ResourceStr | string = '';
  @State transCacheCount: number = 0;
  @State langChangedHint: boolean = false;
  onOpenLogin: () => void = () => {};
  onOpenNotifications: () => void = () => {};
  onOpenDiagnostics: () => void = () => {};

  aboutToAppear(): void {
    this.refreshCacheCount();
    this.refreshTranslationState();
    this.syncProfileState();
    if (this.authState === AuthState.AUTHENTICATED && this.userProfile === null) {
      this.refreshUserProfile(false);
    }
  }

  private async refreshTranslationState(): Promise<void> {
    const kind: TranslationProviderKind = AppServices.preferencesStore.getTranslationProviderKind();
    AppServices.compositeTranslationProvider.setActiveKind(kind);
    AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_PROVIDER, kind);
    this.transBaseUrlInput = AppServices.preferencesStore.getTranslationBaseUrl();
    this.transModelInput = AppServices.preferencesStore.getTranslationModel();
    this.transCacheCount = await AppServices.translationCacheStore.count();
    await AppServices.openAiTranslationProvider.syncConfig(
      this.transBaseUrlInput,
      this.transModelInput
    );
    AppStorage.setOrCreate(
      APP_STORAGE_TRANSLATION_CONFIGURED,
      AppServices.compositeTranslationProvider.isConfigured()
    );
  }

  private async applyLanguage(lang: AppLanguage): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_APP_LANGUAGE, lang);
    await AppServices.preferencesStore.setAppLanguage(lang);
    let effective: string = AppLocaleHelper.normalizeLangCode(lang);
    if (lang === AppLanguage.SYSTEM) {
      try {
        i18n.System.setAppPreferredLanguage('default');
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`Settings reset setAppPreferredLanguage warning: code=${bizErr.code}`);
      }
      try {
        effective = AppLocaleHelper.normalizeLangCode(i18n.System.getSystemLanguage());
      } catch (_err) {
        effective = 'zh';
      }
      try {
        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
        ctx.getApplicationContext().setLanguage(AppLocaleHelper.toHarmonyLocaleTag(effective));
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`Settings setLanguage(system) warning: code=${bizErr.code}`);
      }
    } else {
      try {
        i18n.System.setAppPreferredLanguage(lang);
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`Settings setAppPreferredLanguage warning: code=${bizErr.code}`);
      }
      try {
        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
        ctx.getApplicationContext().setLanguage(lang);
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`Settings setLanguage warning: code=${bizErr.code}`);
      }
    }
    AppStorage.setOrCreate(APP_STORAGE_EFFECTIVE_LANG, effective);
    AppServices.boardLocaleService.clearDynamicMemory();
    await AppServices.boardLocaleService.hydrateFromCache(effective);
    AppServices.bumpBoardLocaleVersion();
    this.langChangedHint = true;
  }

  private async applyTranslationProvider(kind: TranslationProviderKind): Promise<void> {
    AppServices.compositeTranslationProvider.setActiveKind(kind);
    AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_PROVIDER, kind);
    await AppServices.preferencesStore.setTranslationProviderKind(kind);
    AppStorage.setOrCreate(
      APP_STORAGE_TRANSLATION_CONFIGURED,
      AppServices.compositeTranslationProvider.isConfigured()
    );
    this.transFeedback = '';
  }

  private async toggleTranslationEnabled(isOn: boolean): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_ENABLED, isOn);
    await AppServices.preferencesStore.setTranslationEnabled(isOn);
    if (isOn) {
      AppStorage.setOrCreate(
        APP_STORAGE_TRANSLATION_CONFIGURED,
        AppServices.compositeTranslationProvider.isConfigured()
      );
    }
  }

  private async applyTranslationTarget(langCode: string): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_TRANSLATION_TARGET, langCode);
    await AppServices.preferencesStore.setTranslationTargetLang(langCode);
  }

  private async saveTranslationConfig(): Promise<void> {
    const baseUrl: string = this.transBaseUrlInput.trim();
    const model: string = this.transModelInput.trim();
    await AppServices.preferencesStore.setTranslationBaseUrl(baseUrl);
    await AppServices.preferencesStore.setTranslationModel(model);
    if (this.transApiKeyInput.trim().length > 0) {
      await AppServices.openAiTranslationProvider.saveApiKey(this.transApiKeyInput.trim());
      this.transApiKeyInput = '';
    }
    await AppServices.openAiTranslationProvider.syncConfig(baseUrl, model);
    AppStorage.setOrCreate(
      APP_STORAGE_TRANSLATION_CONFIGURED,
      AppServices.compositeTranslationProvider.isConfigured()
    );
    this.transFeedback = $r('app.string.trans_saved_toast');
  }

  private async clearTranslationApiKey(): Promise<void> {
    await AppServices.openAiTranslationProvider.clearApiKey();
    this.transApiKeyInput = '';
    AppStorage.setOrCreate(
      APP_STORAGE_TRANSLATION_CONFIGURED,
      AppServices.compositeTranslationProvider.isConfigured()
    );
    this.transFeedback = $r('app.string.trans_cleared_toast');
  }

  private async clearTranslationCache(): Promise<void> {
    await AppServices.translationCacheStore.clear();
    AppServices.boardLocaleService.clearDynamicMemory();
    AppServices.bumpBoardLocaleVersion();
    this.transCacheCount = 0;
    this.transFeedback = $r('app.string.trans_cache_cleared');
  }

  private syncProfileState(): void {
    this.userProfile = AppServices.currentUserProfile;
  }

  private async refreshUserProfile(forceRefresh: boolean): Promise<void> {
    try {
      const p: UserProfileSummary | null = await AppServices.bbsRepository.getUserProfile(forceRefresh);
      if (p !== null) {
        AppServices.setUserProfile(p);
      }
    } catch (err) {
      SafeLogger.warn(`SettingsView profile load warning: ${String(err)}`);
    }
  }

  private async refreshCacheCount(): Promise<void> {
    this.cachedEntryCount = await AppServices.readCacheStore.getEntryCount();
  }

  private async clearCacheOnly(): Promise<void> {
    await AppServices.clearReadCache();
    this.cachedEntryCount = 0;
    this.cacheFeedback = $r('app.string.settings_cache_cleared');
  }

  private async applyTheme(mode: ThemeMode): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_THEME_MODE, mode);
    await AppServices.preferencesStore.setThemeMode(mode);
    const target: ConfigurationConstant.ColorMode = mode === ThemeMode.LIGHT
      ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
      : (mode === ThemeMode.DARK
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.getApplicationContext().setColorMode(target);
      const isDark: boolean = mode === ThemeMode.DARK ||
        (mode === ThemeMode.SYSTEM && ctx.config?.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      AppStorage.setOrCreate(APP_STORAGE_IS_DARK_MODE, isDark);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Settings setColorMode failed: code=${bizErr.code}`);
    }
  }

  private async applyFontScale(level: FontScaleLevel): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_FONT_SCALE, level);
    await AppServices.preferencesStore.setFontScaleLevel(level);
  }

  private async applyImagePolicy(policy: ImageLoadPolicy): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_IMAGE_POLICY, policy);
    await AppServices.preferencesStore.setImageLoadPolicy(policy);
  }

  private async applyThreadFeedMode(mode: BoardFeedMode): Promise<void> {
    AppStorage.setOrCreate(APP_STORAGE_THREAD_FEED, mode);
    await AppServices.preferencesStore.setThreadFeedMode(mode);
  }

  private async signOut(): Promise<void> {
    await AppServices.clearReadCache();
    await AppServices.draftsStore.clearAll();
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await TopTenWidgetSnapshotStore.clearAndNotify(ctx);
    } catch (_err) {
      // Best-effort widget wipe
    }
    await AppServices.cookieManager.clearAllCookies();
    await AppServices.preferencesStore.setHadVerifiedSession(false);
    AppServices.setUserProfile(null);
    AppServices.clearNavTrail();
    AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
    this.cachedEntryCount = 0;
    this.onOpenLogin();
  }

  private authStateResource(): ResourceStr {
    if (this.authState === AuthState.AUTHENTICATED) {
      return $r('app.string.settings_state_authed');
    }
    if (this.authState === AuthState.EXPIRED) {
      return $r('app.string.settings_state_expired');
    }
    return $r('app.string.settings_state_guest');
  }

  @Builder
  private SectionLabel(label: ResourceStr) {
    Text(label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('sys.color.font_secondary'))
      .padding({ left: 12, top: 6 })
      .width('100%')
  }

  @Builder
  private ThemePill(label: ResourceStr, mode: ThemeMode) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
      .fontWeight(this.themeMode === mode ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.themeMode === mode ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.themeMode === mode ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyTheme(mode);
      })
  }

  @Builder
  private FontPill(label: ResourceStr, level: FontScaleLevel) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
      .fontWeight(this.fontScale === level ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.fontScale === level ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.fontScale === level ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyFontScale(level);
      })
  }

  @Builder
  private ImagePolicyPill(label: ResourceStr, policy: ImageLoadPolicy) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
      .fontWeight(this.imagePolicy === policy ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.imagePolicy === policy ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.imagePolicy === policy ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyImagePolicy(policy);
      })
  }

  @Builder
  private ThreadFeedPill(label: ResourceStr, mode: BoardFeedMode) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
      .fontWeight(this.threadFeedMode === mode ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.threadFeedMode === mode ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.threadFeedMode === mode ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyThreadFeedMode(mode);
      })
  }

  @Builder
  private LanguagePill(label: ResourceStr, lang: AppLanguage) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.appLanguage === lang ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.appLanguage === lang ? $r('sys.color.font_on_primary') : $r('sys.color.font_primary'))
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .margin({ right: 8, bottom: 8 })
      .backgroundColor(this.appLanguage === lang ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyLanguage(lang);
      })
  }

  @Builder
  private TargetLangPill(label: ResourceStr, code: string) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .fontWeight(this.translationTarget === code ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.translationTarget === code ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.translationTarget === code ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyTranslationTarget(code);
      })
  }

  @Builder
  private ProviderPill(label: ResourceStr, kind: TranslationProviderKind) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .fontWeight(this.translationProviderKind === kind ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.translationProviderKind === kind ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.translationProviderKind === kind ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.applyTranslationProvider(kind);
      })
  }

  build() {
    Scroll() {
      Column({ space: DesignTokens.CARD_GAP }) {
        Text($r('app.string.settings_title'))
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')
          .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        // Account & Session grouped card
        this.SectionLabel($r('app.string.settings_section_account'))
        Column() {
          Row({ space: DesignTokens.CARD_GAP }) {
            if (this.userProfile !== null && this.userProfile.avatarUrl.length > 0) {
              AvatarImageView({ avatarUrl: this.userProfile.avatarUrl })
            } else {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.person_fill'))
                  .fontSize(20)
                  .fontColor([$r('sys.color.brand')])
              }
              .width(36)
              .height(36)
              .borderRadius(18)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
            }

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text(this.userProfile !== null && this.userProfile.nickname.length > 0
                  ? this.userProfile.nickname
                  : this.authStateResource())
                  .fontSize(DesignTokens.scaledFont(16, this.fontScale))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (this.userProfile !== null && this.userProfile.verified) {
                  Text($r('app.string.profile_verified_badge'))
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.brand'))
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .borderRadius(4)
                }
              }
              .width('100%')

              if (this.userProfile !== null && (this.userProfile.level.length > 0 || this.userProfile.postCount > 0)) {
                Row({ space: DesignTokens.SPACE_SM }) {
                  if (this.userProfile.level.length > 0) {
                    Row({ space: 0 }) {
                      Text($r('app.string.profile_level_prefix'))
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                      Text(this.userProfile.level)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                  }
                  if (this.userProfile.postCount > 0) {
                    Row({ space: 0 }) {
                      Text($r('app.string.profile_posts_prefix'))
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                      Text(`${this.userProfile.postCount}`)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                  }
                }
                .width('100%')
              } else {
                Text(this.authStateResource())
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            if (this.authState === AuthState.AUTHENTICATED) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .fontSize(15)
                  .fontColor([$r('sys.color.brand')])
              }
              .width(32)
              .height(32)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .accessibilityText($r('app.string.action_refresh'))
              .onClick(() => {
                this.refreshUserProfile(true);
              })
            }
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 64, right: DesignTokens.SPACE_MD })

          Row({ space: DesignTokens.CARD_GAP }) {
            Text($r('app.string.settings_open_notifications'))
              .fontSize(DesignTokens.scaledFont(15, this.fontScale))
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
            if (this.unreadCount > 0) {
              Text(this.unreadCount > 99 ? '99+' : `${this.unreadCount}`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_on_primary'))
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .backgroundColor($r('sys.color.alert'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)
            }
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([$r('sys.color.icon_secondary')])
          }
          .width('100%')
          .height(DesignTokens.LIST_ROW_HEIGHT)
          .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
          .onClick(() => {
            this.onOpenNotifications();
          })

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })

          Row({ space: DesignTokens.CARD_GAP }) {
            Text($r('app.string.settings_open_login'))
              .fontSize(DesignTokens.scaledFont(15, this.fontScale))
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([$r('sys.color.icon_secondary')])
          }
          .width('100%')
          .height(DesignTokens.LIST_ROW_HEIGHT)
          .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
          .onClick(() => {
            this.onOpenLogin();
          })

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })

          Row({ space: DesignTokens.CARD_GAP }) {
            Text($r('app.string.settings_open_diagnostics'))
              .fontSize(DesignTokens.scaledFont(15, this.fontScale))
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([$r('sys.color.icon_secondary')])
          }
          .width('100%')
          .height(DesignTokens.LIST_ROW_HEIGHT)
          .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
          .onClick(() => {
            this.onOpenDiagnostics();
          })

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })

          Row({ space: DesignTokens.CARD_GAP }) {
            Text($r('app.string.settings_logout'))
              .fontSize(DesignTokens.scaledFont(15, this.fontScale))
              .fontColor($r('sys.color.alert'))
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(18)
              .fontColor([$r('sys.color.alert')])
          }
          .width('100%')
          .height(DesignTokens.LIST_ROW_HEIGHT)
          .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
          .onClick(() => {
            this.signOut();
          })
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Theme segmented pill card
        this.SectionLabel($r('app.string.settings_section_theme'))
        Column() {
          Row({ space: 4 }) {
            this.ThemePill($r('app.string.theme_system'), ThemeMode.SYSTEM)
            this.ThemePill($r('app.string.theme_light'), ThemeMode.LIGHT)
            this.ThemePill($r('app.string.theme_dark'), ThemeMode.DARK)
          }
          .width('100%')
          .padding(4)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Font scale segmented pill card
        this.SectionLabel($r('app.string.settings_section_font'))
        Column({ space: DesignTokens.CARD_GAP }) {
          Row({ space: 4 }) {
            this.FontPill($r('app.string.font_small'), FontScaleLevel.SMALL)
            this.FontPill($r('app.string.font_default'), FontScaleLevel.DEFAULT)
            this.FontPill($r('app.string.font_large'), FontScaleLevel.LARGE)
            this.FontPill($r('app.string.font_xlarge'), FontScaleLevel.XLARGE)
          }
          .width('100%')
          .padding(4)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_CAPSULE)

          Text($r('app.string.font_preview_sample'))
            .fontSize(DesignTokens.scaledFont(15, this.fontScale))
            .fontColor($r('sys.color.font_secondary'))
            .lineHeight(DesignTokens.scaledFont(22, this.fontScale))
            .width('100%')
            .padding({ left: 4, right: 4 })
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Image load policy segmented pill card
        this.SectionLabel($r('app.string.settings_section_image_policy'))
        Column() {
          Row({ space: 4 }) {
            this.ImagePolicyPill($r('app.string.image_policy_always'), ImageLoadPolicy.ALWAYS)
            this.ImagePolicyPill($r('app.string.image_policy_wifi'), ImageLoadPolicy.WIFI_ONLY)
            this.ImagePolicyPill($r('app.string.image_policy_manual'), ImageLoadPolicy.MANUAL)
          }
          .width('100%')
          .padding(4)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Thread floor reading mode (continuous vs paged)
        this.SectionLabel($r('app.string.settings_section_thread_feed'))
        Column() {
          Row({ space: 4 }) {
            this.ThreadFeedPill($r('app.string.board_feed_continuous'), BoardFeedMode.CONTINUOUS)
            this.ThreadFeedPill($r('app.string.board_feed_paged'), BoardFeedMode.PAGED)
          }
          .width('100%')
          .padding(4)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Language selector card (M3.1)
        this.SectionLabel($r('app.string.settings_section_language'))
        Column({ space: DesignTokens.SPACE_SM }) {
          Flex({ wrap: FlexWrap.Wrap }) {
            this.LanguagePill($r('app.string.lang_system'), AppLanguage.SYSTEM)
            this.LanguagePill($r('app.string.lang_zh'), AppLanguage.ZH_CN)
            this.LanguagePill($r('app.string.lang_en'), AppLanguage.EN_US)
            this.LanguagePill($r('app.string.lang_ko'), AppLanguage.KO_KR)
            this.LanguagePill($r('app.string.lang_ja'), AppLanguage.JA_JP)
          }
          .width('100%')

          if (this.langChangedHint) {
            Text($r('app.string.lang_restart_hint'))
              .fontSize(12)
              .fontColor($r('sys.color.brand'))
              .width('100%')
          }
        }
        .width('100%')
        .padding({
          left: DesignTokens.SPACE_MD,
          right: DesignTokens.SPACE_SM,
          top: DesignTokens.SPACE_MD,
          bottom: DesignTokens.SPACE_SM
        })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Content Translation card (M3.1 — cookie-free OpenAI-compatible provider)
        this.SectionLabel($r('app.string.settings_section_translation'))
        Column({ space: DesignTokens.SPACE_SM }) {
          Row({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.trans_enable_label'))
              .fontSize(DesignTokens.scaledFont(14, this.fontScale))
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.translationEnabled })
              .onChange((isOn: boolean) => {
                this.toggleTranslationEnabled(isOn);
              })
          }
          .width('100%')

          if (this.translationEnabled) {
            Text($r('app.string.trans_provider_label'))
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')

            Row({ space: 4 }) {
              this.ProviderPill($r('app.string.trans_provider_free'), TranslationProviderKind.FREE_ONLINE)
              this.ProviderPill($r('app.string.trans_provider_openai'), TranslationProviderKind.OPENAI_COMPATIBLE)
            }
            .width('100%')
            .padding(4)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(DesignTokens.RADIUS_CAPSULE)

            Text($r('app.string.trans_target_label'))
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')

            Row({ space: 4 }) {
              this.TargetLangPill($r('app.string.lang_en'), 'en')
              this.TargetLangPill($r('app.string.lang_ko'), 'ko')
              this.TargetLangPill($r('app.string.lang_ja'), 'ja')
              this.TargetLangPill($r('app.string.lang_zh'), 'zh')
            }
            .width('100%')
            .padding(4)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(DesignTokens.RADIUS_CAPSULE)

            if (this.translationProviderKind === TranslationProviderKind.FREE_ONLINE) {
              Text($r('app.string.trans_free_ready_note'))
                .fontSize(11)
                .fontColor($r('sys.color.brand'))
                .lineHeight(17)
                .width('100%')
            } else {
              Text($r('app.string.trans_endpoint_label'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              TextInput({ text: this.transBaseUrlInput, placeholder: $r('app.string.trans_endpoint_placeholder') })
                .width('100%')
                .height(40)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
                .onChange((val: string) => {
                  this.transBaseUrlInput = val;
                })

              Text($r('app.string.trans_model_label'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              TextInput({ text: this.transModelInput, placeholder: $r('app.string.trans_model_placeholder') })
                .width('100%')
                .height(40)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
                .onChange((val: string) => {
                  this.transModelInput = val;
                })

              Row({ space: DesignTokens.SPACE_SM }) {
                Text($r('app.string.trans_apikey_label'))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                  .layoutWeight(1)
                Text(AppServices.openAiTranslationProvider.isConfigured()
                  ? $r('app.string.trans_apikey_saved')
                  : $r('app.string.trans_apikey_not_set'))
                  .fontSize(11)
                  .fontColor(AppServices.openAiTranslationProvider.isConfigured() ? $r('sys.color.brand') : $r('sys.color.warning'))
              }
              .width('100%')

              TextInput({ text: this.transApiKeyInput, placeholder: $r('app.string.trans_apikey_placeholder') })
                .width('100%')
                .height(40)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
                .onChange((val: string) => {
                  this.transApiKeyInput = val;
                })

              Row({ space: DesignTokens.SPACE_SM }) {
                Button($r('app.string.trans_save_btn'), { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(38)
                  .fontSize(13)
                  .backgroundColor($r('sys.color.brand'))
                  .fontColor($r('sys.color.font_on_primary'))
                  .onClick(() => {
                    this.saveTranslationConfig();
                  })

                if (AppServices.openAiTranslationProvider.isConfigured()) {
                  Button($r('app.string.trans_clear_key_btn'), { type: ButtonType.Capsule })
                    .height(38)
                    .fontSize(13)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .fontColor($r('sys.color.alert'))
                    .onClick(() => {
                      this.clearTranslationApiKey();
                    })
                }
              }
              .width('100%')
            }

            Row({ space: DesignTokens.SPACE_XS }) {
              Text($r('app.string.trans_cache_count_prefix'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
              Text(`${this.transCacheCount}`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
              Blank()
              Text($r('app.string.trans_cache_clear_btn'))
                .fontSize(12)
                .fontColor($r('sys.color.brand'))
                .onClick(() => {
                  this.clearTranslationCache();
                })
            }
            .width('100%')

            if (this.transFeedback !== '') {
              Text(this.transFeedback)
                .fontSize(12)
                .fontColor($r('sys.color.brand'))
                .width('100%')
            }

            Text($r('app.string.trans_privacy_note'))
              .fontSize(11)
              .fontColor($r('sys.color.font_tertiary'))
              .lineHeight(16)
              .width('100%')
          }
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Cache & storage card
        this.SectionLabel($r('app.string.settings_section_cache'))
        Column({ space: DesignTokens.SPACE_SM }) {
          Row({ space: DesignTokens.SPACE_XS }) {
            Text($r('app.string.settings_cache_count_prefix'))
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontColor($r('sys.color.font_secondary'))
            Text(`${this.cachedEntryCount}`)
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
          }
          .width('100%')

          Button($r('app.string.settings_cache_clear'), { type: ButtonType.Capsule })
            .width('100%')
            .height(42)
            .fontSize(DesignTokens.scaledFont(14, this.fontScale))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .fontColor($r('sys.color.font_primary'))
            .onClick(() => {
              this.clearCacheOnly();
            })

          if (this.cacheFeedback !== '') {
            Text(this.cacheFeedback)
              .fontSize(12)
              .fontColor($r('sys.color.brand'))
              .width('100%')
          }
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Desktop Keyboard Shortcuts reference card (shown on MD/LG/XL split-capable windows)
        if (BreakpointHelper.isSplitCapable(this.currentBreakpoint)) {
          this.SectionLabel($r('app.string.settings_shortcuts_section'))
          Column({ space: 6 }) {
            Row() {
              Text('Ctrl + 1–4').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('sys.color.brand')).width(96)
              Text($r('app.string.shortcut_tabs_label')).fontSize(12).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
            }.width('100%')
            Row() {
              Text('Ctrl + F').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('sys.color.brand')).width(96)
              Text($r('app.string.shortcut_search_label')).fontSize(12).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
            }.width('100%')
            Row() {
              Text('Ctrl + R / F5').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('sys.color.brand')).width(96)
              Text($r('app.string.shortcut_refresh_label')).fontSize(12).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
            }.width('100%')
            Row() {
              Text('Ctrl + ← / →').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('sys.color.brand')).width(96)
              Text($r('app.string.shortcut_pages_label')).fontSize(12).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
            }.width('100%')
            Row() {
              Text('Esc').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('sys.color.brand')).width(96)
              Text($r('app.string.shortcut_back_label')).fontSize(12).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
            }.width('100%')
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }

        // About & Legal card
        this.SectionLabel($r('app.string.settings_section_about'))
        Column({ space: DesignTokens.SPACE_SM }) {
          UnofficialBanner({
            message: $r('app.string.unofficial_banner_short'),
            isWarning: false,
            compact: false
          })

          Text($r('app.string.disclaimer_body_affiliation'))
            .fontSize(DesignTokens.scaledFont(13, this.fontScale))
            .fontColor($r('sys.color.font_secondary'))
            .lineHeight(DesignTokens.scaledFont(20, this.fontScale))
            .width('100%')

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5)

          Text($r('app.string.about_bundle_label'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .width('100%')

          Text($r('app.string.about_version_label'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .width('100%')

          Text($r('app.string.about_license_label'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .width('100%')

          Text($r('app.string.about_i18n_note'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .lineHeight(18)
            .width('100%')

          Row({ space: DesignTokens.SPACE_XS }) {
            Text($r('app.string.about_breakpoint_label'))
              .fontSize(12)
              .fontColor($r('sys.color.font_tertiary'))
            Text(this.currentBreakpoint)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
          }
          .width('100%')
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)
      }
      .width('100%')
      .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        bottom: BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? 24 : 96
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
