import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_FONT_SCALE,
  FontScaleLevel,
  SafeLogger,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { WebFallbackParam } from '../model/NavRouteParams';

@Component
export struct WebFallbackPage {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @Prop webParam: WebFallbackParam = { path: '/home', title: '' };
  @State targetUrl: string = PKU_BBS_ORIGIN;
  @State currentSanitizedUrl: string = PKU_BBS_ORIGIN;
  @State blockedHostNotice: string = '';
  private webController: webview.WebviewController = new webview.WebviewController();
  onBack: () => void = () => {};

  aboutToAppear(): void {
    const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, this.webParam.path);
    this.targetUrl = resolved !== null ? resolved : PKU_BBS_ORIGIN;
    this.currentSanitizedUrl = sanitizeUrlForLog(this.targetUrl);
  }

  build() {
    Column() {
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })

      Column({ space: 4 }) {
        Row({ space: DesignTokens.SPACE_SM }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(20)
              .fontColor([$r('sys.color.icon_primary')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText($r('app.string.action_back'))
          .onClick(() => {
            this.onBack();
          })

          Text(this.webParam.title.length > 0 ? this.webParam.title : $r('app.string.web_fallback_title'))
            .fontSize(DesignTokens.scaledFont(16, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(18)
              .fontColor([$r('sys.color.brand')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText($r('app.string.action_refresh'))
          .onClick(() => {
            try {
              this.webController.refresh();
            } catch (err) {
              const bizErr = err as BusinessError;
              SafeLogger.warn(`WebFallback refresh warning: code=${bizErr.code}`);
            }
          })
        }
        .width('100%')

        Text(this.currentSanitizedUrl)
          .fontSize(11)
          .fontColor($r('sys.color.font_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 4 })
          .width('100%')

        if (this.blockedHostNotice.length > 0) {
          Row({ space: 4 }) {
            Text($r('app.string.web_fallback_blocked'))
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
          .padding({ left: 4 })
        }
      }
      .width('100%')
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      Web({ src: this.targetUrl, controller: this.webController })
        .layoutWeight(1)
        .width('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(false)
        .geolocationAccess(false)
        .mixedMode(MixedMode.None)
        .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
          const reqUrl: string = event.data.getRequestUrl();
          const isMain: boolean = event.data.isMainFrame();
          if (HostAllowlist.isBbsCookieHost(reqUrl)) {
            if (isMain) {
              this.blockedHostNotice = '';
              this.currentSanitizedUrl = sanitizeUrlForLog(reqUrl);
            }
            return false;
          }
          // Allow HTTPS subresources (e.g., images/CDNs) while blocking cleartext or external top-level navigation
          if (!isMain && reqUrl.toLowerCase().startsWith('https://')) {
            SafeLogger.info(`[WEB-SUB] ${sanitizeUrlForLog(reqUrl)}`);
            return false;
          }
          if (isMain) {
            this.blockedHostNotice = sanitizeUrlForLog(reqUrl);
            SafeLogger.warn(`WebFallback blocked external top-level host: ${this.blockedHostNotice}`);
          }
          return true;
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
