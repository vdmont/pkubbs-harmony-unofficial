import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_FONT_SCALE,
  AuthState,
  FontScaleLevel,
  SafeLogger,
  SessionStatus,
  UserProfileSummary,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import {
  HostAllowlist,
  PKU_BBS_HOME_URL,
  PKU_BBS_IAAA_REMEMBER_URL,
  PKU_BBS_ORIGIN,
  VerifySessionOutcome
} from '@pkubbs/common_network';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

@Component
export struct LoginWebViewView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @State currentSanitizedUrl: string = PKU_BBS_ORIGIN;
  @State blockedHostNotice: string = '';
  @State cookieCount: number = 0;
  @State isVerifying: boolean = false;
  @State tipResource: ResourceStr = $r('app.string.login_no_cookie_yet');
  private webController: webview.WebviewController = new webview.WebviewController();
  private autoEntered: boolean = false;
  @Prop isReAuthModal: boolean = false;
  onCancelReAuth: () => void = () => {};
  onEnterShell: () => void = () => {};

  aboutToAppear(): void {
    const existing: SessionStatus = AppServices.cookieManager.syncFromWebView();
    this.cookieCount = existing.cookieCount;
  }

  private async verifyAndMaybeEnter(): Promise<void> {
    if (this.isVerifying) {
      return;
    }
    this.isVerifying = true;
    this.tipResource = $r('app.string.login_verifying');
    try {
      const status: SessionStatus = AppServices.cookieManager.syncFromWebView();
      this.cookieCount = status.cookieCount;
      if (status.cookieCount === 0) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
        this.tipResource = $r('app.string.login_no_cookie_yet');
        return;
      }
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
        await AppServices.cookieManager.flushToDisk();
        this.autoEntered = true;
        this.onEnterShell();
      } else {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
        this.tipResource = $r('app.string.login_need_iaaa_tip');
      }
    } finally {
      this.isVerifying = false;
    }
  }

  private async clearAndReload(): Promise<void> {
    if (this.isVerifying) {
      return;
    }
    await AppServices.cookieManager.clearAllCookies();
    await AppServices.preferencesStore.setHadVerifiedSession(false);
    AppServices.setUserProfile(null);
    AppServices.clearNavTrail();
    AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
    this.cookieCount = 0;
    this.blockedHostNotice = '';
    this.autoEntered = false;
    this.tipResource = $r('app.string.login_no_cookie_yet');
    try {
      this.webController.loadUrl(PKU_BBS_ORIGIN);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`WebView reload after clear failed: code=${bizErr.code}`);
    }
  }

  build() {
    Column() {
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })

      // Native HarmonyOS header bar
      Column({ space: 6 }) {
        Row({ space: DesignTokens.SPACE_SM }) {
          if (this.isReAuthModal) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(18)
                .fontColor([$r('sys.color.icon_primary')])
            }
            .width(40)
            .height(40)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .accessibilityText($r('app.string.login_close_reauth'))
            .onClick(() => {
              this.onCancelReAuth();
            })
          }

          Text($r('app.string.login_title'))
            .fontSize(DesignTokens.scaledFont(19, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(20)
              .fontColor([$r('sys.color.icon_primary')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText($r('app.string.login_reload'))
          .onClick(() => {
            try {
              this.webController.refresh();
            } catch (err) {
              const bizErr = err as BusinessError;
              SafeLogger.warn(`WebView refresh warning: code=${bizErr.code}`);
            }
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(20)
              .fontColor([$r('sys.color.alert')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText($r('app.string.login_clear'))
          .onClick(() => {
            this.clearAndReload();
          })
        }
        .width('100%')

        Text($r('app.string.login_hint'))
          .fontSize(DesignTokens.scaledFont(12, this.fontScale))
          .fontColor($r('sys.color.font_secondary'))
          .lineHeight(DesignTokens.scaledFont(17, this.fontScale))
          .width('100%')

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
              .fontSize(15)
              .fontColor([$r('sys.color.brand')])
            Text($r('app.string.login_iaaa_remember_btn'))
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
          }
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height(36)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onClick(() => {
          this.blockedHostNotice = '';
          try {
            this.webController.loadUrl(PKU_BBS_IAAA_REMEMBER_URL);
          } catch (err) {
            const bizErr = err as BusinessError;
            SafeLogger.warn(`WebView load IAAA remember URL failed: code=${bizErr.code}`);
          }
        })

        Row({ space: DesignTokens.SPACE_XS }) {
          Text($r('app.string.login_current_url_prefix'))
            .fontSize(11)
            .fontColor($r('sys.color.font_tertiary'))
          Text(this.currentSanitizedUrl)
            .fontSize(11)
            .fontColor($r('sys.color.brand'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')

        if (this.blockedHostNotice.length > 0) {
          Row({ space: DesignTokens.SPACE_XS }) {
            Text($r('app.string.login_blocked_prefix'))
              .fontSize(11)
              .fontColor($r('sys.color.alert'))
            Text(this.blockedHostNotice)
              .fontSize(11)
              .fontColor($r('sys.color.alert'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        top: 10,
        bottom: 10
      })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      Web({ src: PKU_BBS_ORIGIN, controller: this.webController })
        .layoutWeight(1)
        .width('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(false)
        .geolocationAccess(false)
        .mixedMode(MixedMode.None)
        .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
          const reqUrl: string = event.data.getRequestUrl();
          const sanitized: string = sanitizeUrlForLog(reqUrl);
          if (!HostAllowlist.isWebLoginUrlAllowed(reqUrl)) {
            SafeLogger.warn(`Blocked login WebView navigation: ${sanitized}`);
            this.blockedHostNotice = sanitized;
            return true;
          }
          AppServices.recordNavHop(sanitized);
          return false;
        })
        .onPageEnd((event: OnPageEndEvent) => {
          const sanitized: string = sanitizeUrlForLog(event.url);
          this.currentSanitizedUrl = sanitized;
          AppServices.recordNavHop(sanitized);
          if (HostAllowlist.isBbsCookieHost(event.url)) {
            const status: SessionStatus = AppServices.cookieManager.syncFromWebView();
            this.cookieCount = status.cookieCount;
            // Auto-complete login strictly when redirected to /home (NOT /login)
            if (sanitized.toLowerCase() === PKU_BBS_HOME_URL.toLowerCase() &&
              status.cookieCount > 0 && !this.autoEntered) {
              this.autoEntered = true;
              AppServices.cookieManager.markAuthenticated();
              AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.AUTHENTICATED);
              AppServices.preferencesStore.setHadVerifiedSession(true);
              AppServices.cookieManager.flushToDisk();
              this.onEnterShell();
            }
          }
        })

      // Fixed-height bottom action bar (no layout shift!)
      Column({ space: DesignTokens.SPACE_SM }) {
        Row({ space: DesignTokens.SPACE_SM }) {
          if (this.isVerifying) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
          }
          Text(this.tipResource)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(2)
            .layoutWeight(1)
        }
        .width('100%')
        .height(32)
        .alignItems(VerticalAlign.Center)

        Row({ space: DesignTokens.SPACE_SM }) {
          Button($r('app.string.login_sync_btn'), { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(DesignTokens.MIN_TOUCH_TARGET)
            .fontSize(DesignTokens.scaledFont(14, this.fontScale))
            .fontWeight(FontWeight.Medium)
            .backgroundColor($r('sys.color.brand'))
            .fontColor($r('sys.color.font_on_primary'))
            .onClick(() => {
              this.verifyAndMaybeEnter();
            })

          Button($r('app.string.login_enter_shell'), { type: ButtonType.Capsule })
            .height(DesignTokens.MIN_TOUCH_TARGET)
            .fontSize(DesignTokens.scaledFont(13, this.fontScale))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .fontColor($r('sys.color.font_primary'))
            .onClick(() => {
              this.onEnterShell();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        top: 10,
        bottom: DesignTokens.SPACE_MD
      })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { top: 0.5 }, color: $r('sys.color.comp_divider') })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
