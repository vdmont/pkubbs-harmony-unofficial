import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_IMAGE_POLICY,
  APP_STORAGE_THEME_MODE,
  AuthState,
  BreakpointType,
  FontScaleLevel,
  ImageLoadPolicy,
  SafeLogger,
  ThemeMode
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

@Component
export struct SettingsView {
  @StorageProp(APP_STORAGE_AUTH_STATE) authState: AuthState = AuthState.UNAUTHENTICATED;
  @StorageProp(APP_STORAGE_THEME_MODE) themeMode: ThemeMode = ThemeMode.SYSTEM;
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_IMAGE_POLICY) imagePolicy: ImageLoadPolicy = ImageLoadPolicy.ALWAYS;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @State cachedEntryCount: number = 0;
  @State cacheFeedback: ResourceStr | string = '';
  onOpenLogin: () => void = () => {};
  onOpenDiagnostics: () => void = () => {};

  aboutToAppear(): void {
    this.refreshCacheCount();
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

  private async signOut(): Promise<void> {
    await AppServices.clearReadCache();
    await AppServices.cookieManager.clearAllCookies();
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
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.person_fill'))
                .fontSize(20)
                .fontColor([$r('sys.color.brand')])
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_tertiary'))

            Column({ space: 2 }) {
              Text($r('app.string.settings_auth_state_label'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
              Text(this.authStateResource())
                .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)

          Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 64, right: DesignTokens.SPACE_MD })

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
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, bottom: DesignTokens.SPACE_LG })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
