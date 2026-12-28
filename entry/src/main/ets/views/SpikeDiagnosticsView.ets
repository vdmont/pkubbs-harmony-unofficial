import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_FONT_SCALE,
  AuthState,
  FontScaleLevel,
  M02StructureReport,
  SessionStatus,
  SpikeProbeResult
} from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_HOME_URL, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { DesignTokens } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';
import { TopTenWidgetSnapshotStore } from '../services/TopTenWidgetSnapshotStore';

/**
 * Native HarmonyOS grouped diagnostic card for Phase 0 M0.1 / M0.2 verification.
 * Designed for zero layout shift, zero button blink, and clean Emulator rendering:
 * - Fixed-height status header row with static SymbolGlyph status indicator.
 * - No .enabled(false) opacity toggling, .clip(true), or .stateStyles on rounded cards inside Scroll.
 */
@Component
export struct SpikeDiagnosticsView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @State cookieNamesSummary: string = '';
  @State navTrailSummary: string = '';
  @State isBusy: boolean = false;
  @State probeSummary: string = '';
  @State unauthSummary: string = '';
  @State m02Summary: string = '';
  @State m02LoginRedirectWarn: boolean = false;
  @State m02SamplePaths: string[] = [];
  @State m20Summary: string = '';
  @State actionFeedback: ResourceStr | string = '';
  onLoggedOut: () => void = () => {};

  aboutToAppear(): void {
    this.refreshLocalSnapshot();
  }

  private refreshLocalSnapshot(): void {
    const status: SessionStatus = AppServices.cookieManager.syncFromWebView();
    this.cookieNamesSummary = status.cookieNames.length > 0
      ? `[${status.cookieCount}] ${status.cookieNames.join(', ')}`
      : '';
    this.navTrailSummary = AppServices.navTrail.join('\n');
  }

  private async runRcpProbe(): Promise<void> {
    if (this.isBusy) {
      return;
    }
    this.isBusy = true;
    this.actionFeedback = '';
    this.refreshLocalSnapshot();
    try {
      const result: SpikeProbeResult = await AppServices.bbsHttpClient.probeGet(PKU_BBS_ORIGIN);
      const setNames: string = result.setCookieNames.length > 0 ? result.setCookieNames.join(', ') : '-';
      this.probeSummary =
        `HTTP ${result.statusCode} | ${result.durationMs}ms | cookieAttached=${result.cookieHeaderAttached}\n` +
        `Final: ${result.finalSanitizedUrl}\n` +
        `Type: ${result.contentType || '-'} (${result.detectedKind}) | Bytes: ${result.bodyByteLength}\n` +
        `Set-Cookie names: ${setNames}`;
    } catch (err) {
      const bizErr = err as BusinessError;
      this.probeSummary = `Probe error: code=${bizErr.code} ${bizErr.message ?? ''}`;
    } finally {
      this.isBusy = false;
    }
  }

  private async runUnauthProbe(): Promise<void> {
    if (this.isBusy) {
      return;
    }
    this.isBusy = true;
    this.actionFeedback = '';
    try {
      const result: SpikeProbeResult =
        await AppServices.unauthenticatedHttpClient.probeUnauthenticatedGet(PKU_BBS_HOME_URL);
      this.unauthSummary =
        `HTTP ${result.statusCode} | ${result.durationMs}ms | cookieAttached=${result.cookieHeaderAttached}\n` +
        `Final: ${result.finalSanitizedUrl}\n` +
        `Type: ${result.contentType || '-'} (${result.detectedKind}) | Bytes: ${result.bodyByteLength}`;
    } catch (err) {
      const bizErr = err as BusinessError;
      this.unauthSummary = `Unauth probe error: code=${bizErr.code} ${bizErr.message ?? ''}`;
    } finally {
      this.isBusy = false;
    }
  }

  private async runM02StructureInspect(targetUrl: string): Promise<void> {
    if (this.isBusy) {
      return;
    }
    this.isBusy = true;
    this.actionFeedback = '';
    this.refreshLocalSnapshot();
    try {
      const report: M02StructureReport = await AppServices.bbsHttpClient.inspectStructure(targetUrl);
      this.m02LoginRedirectWarn = report.isLoginRedirect;
      if (report.isLoginRedirect) {
        AppServices.cookieManager.markUnauthenticated();
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.UNAUTHENTICATED);
      } else if (report.statusCode === 200) {
        AppServices.cookieManager.markAuthenticated();
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.AUTHENTICATED);
      }
      const routesPreview: string = report.uniqueRouteTemplates.slice(0, 12).join(', ');
      const nonBoardPreview: string = report.nonBoardRouteTemplates.slice(0, 12).join(', ');
      const apiPreview: string = report.apiPatternHints.slice(0, 10).join(', ');
      const nuxtPreview: string = report.nuxtTopKeys.slice(0, 12).join(', ');
      this.m02Summary =
        `HTTP ${report.statusCode} | ${report.finalSanitizedUrl} | ${report.bodyByteLength}B | loginRedirect=${report.isLoginRedirect}\n` +
        `Nuxt: ${report.hasNuxtData} (${report.nuxtDataByteLength}B) | Keys (${report.nuxtTopKeys.length}): ${nuxtPreview || '-'}\n` +
        `NonBoard (${report.nonBoardRouteTemplates.length}): ${nonBoardPreview || '-'}\n` +
        `Routes (${report.uniqueRouteTemplates.length}): ${routesPreview || '-'}\n` +
        `Scripts (${report.scriptSrcs.length}) | API hints (${report.apiPatternHints.length}): ${apiPreview || '-'}\n` +
        `Landmarks: ${report.landmarkContainers.length} | Skeletons: ${report.skeletonLines.length} (hilog tag PKUBBS [M02])`;
      this.m02SamplePaths = report.sampleInternalPaths.slice(0, 8);
    } catch (err) {
      const bizErr = err as BusinessError;
      this.m02Summary = `M0.2 inspect error: code=${bizErr.code} ${bizErr.message ?? ''}`;
    } finally {
      this.isBusy = false;
    }
  }

  private async runM20Spike(): Promise<void> {
    if (this.isBusy) {
      return;
    }
    this.isBusy = true;
    this.actionFeedback = '';
    this.refreshLocalSnapshot();
    try {
      this.m20Summary = await AppServices.bbsHttpClient.runM20ReadOnlySpike();
    } catch (err) {
      const bizErr = err as BusinessError;
      this.m20Summary = `M2.0 spike error: code=${bizErr.code} ${bizErr.message ?? ''}`;
    } finally {
      this.isBusy = false;
    }
  }

  private async flushCookies(): Promise<void> {
    if (this.isBusy) {
      return;
    }
    await AppServices.cookieManager.flushToDisk();
    this.actionFeedback = $r('app.string.diag_flush_done');
  }

  private async logoutAndClear(): Promise<void> {
    if (this.isBusy) {
      return;
    }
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
    this.cookieNamesSummary = '';
    this.navTrailSummary = '';
    this.probeSummary = '';
    this.unauthSummary = '';
    this.m02Summary = '';
    this.m02LoginRedirectWarn = false;
    this.m02SamplePaths = [];
    this.m20Summary = '';
    this.actionFeedback = $r('app.string.diag_logout_done');
    this.onLoggedOut();
  }

  @Builder
  private ActionRow(symbol: Resource, tint: ResourceColor, label: ResourceStr, destructive: boolean, handler: () => void) {
    Row({ space: DesignTokens.CARD_GAP }) {
      SymbolGlyph(symbol)
        .fontSize(20)
        .fontColor([tint])
      Text(label)
        .fontSize(DesignTokens.scaledFont(14, this.fontScale))
        .fontWeight(FontWeight.Medium)
        .fontColor(destructive ? $r('sys.color.alert') : $r('sys.color.font_primary'))
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.icon_secondary')])
    }
    .width('100%')
    .height(DesignTokens.LIST_ROW_HEIGHT)
    .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
    .onClick(() => {
      handler();
    })
  }

  @Builder
  private ResultBlock(title: ResourceStr, content: string) {
    Column({ space: DesignTokens.SPACE_XS }) {
      Text(title)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text(content)
        .fontSize(11)
        .fontColor($r('sys.color.font_secondary'))
        .lineHeight(17)
        .copyOption(CopyOptions.LocalDevice)
    }
    .width('100%')
    .padding(12)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .borderRadius(DesignTokens.RADIUS_CONTROL)
  }

  build() {
    Column({ space: DesignTokens.CARD_GAP }) {
      // Header card with fixed-height status row (zero blink / zero shift)
      Column({ space: DesignTokens.SPACE_SM }) {
        Text($r('app.string.diag_title'))
          .fontSize(DesignTokens.scaledFont(16, this.fontScale))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')

        Text($r('app.string.diag_privacy_note'))
          .fontSize(DesignTokens.scaledFont(12, this.fontScale))
          .fontColor($r('sys.color.font_secondary'))
          .lineHeight(DesignTokens.scaledFont(17, this.fontScale))
          .width('100%')

        Row({ space: DesignTokens.SPACE_SM }) {
          if (this.isBusy) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
          } else {
            SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
          }
          Text(this.isBusy ? $r('app.string.diag_status_busy') : $r('app.string.diag_status_idle'))
            .fontSize(12)
            .fontColor(this.isBusy ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .height(32)
        .padding({ left: 10, right: 10 })
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(DesignTokens.RADIUS_CAPSULE)
        .alignItems(VerticalAlign.Center)

        if (this.m02LoginRedirectWarn) {
          Row({ space: DesignTokens.SPACE_SM }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
              .fontSize(16)
              .fontColor([$r('sys.color.warning')])
            Text($r('app.string.diag_login_redirect_warning'))
              .fontSize(12)
              .fontColor($r('sys.color.warning'))
              .lineHeight(17)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(10)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_SM)
        }

        Column({ space: DesignTokens.SPACE_XS }) {
          Text($r('app.string.diag_cookie_names_label'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
          if (this.cookieNamesSummary.length > 0) {
            Text(this.cookieNamesSummary)
              .fontSize(12)
              .fontColor($r('sys.color.brand'))
          } else {
            Text($r('app.string.diag_none'))
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(DesignTokens.RADIUS_SM)

        if (this.navTrailSummary.length > 0) {
          Column({ space: DesignTokens.SPACE_XS }) {
            Text($r('app.string.diag_nav_trail_label'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text(this.navTrailSummary)
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
              .lineHeight(16)
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_SM)
        }
      }
      .width('100%')
      .padding(DesignTokens.SPACE_MD)
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .borderRadius(DesignTokens.RADIUS_CARD)

      // Native HarmonyOS grouped list actions card
      Column() {
        this.ActionRow($r('sys.symbol.checkmark_circle_fill'), $r('sys.color.brand'), $r('app.string.diag_btn_probe'), false, () => {
          this.runRcpProbe();
        })
        Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 48, right: DesignTokens.SPACE_MD })

        this.ActionRow($r('sys.symbol.arrow_clockwise'), $r('sys.color.icon_primary'), $r('app.string.diag_btn_flush'), false, () => {
          this.flushCookies();
        })
        Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 48, right: DesignTokens.SPACE_MD })

        this.ActionRow($r('sys.symbol.wifi_slash'), $r('sys.color.icon_primary'), $r('app.string.diag_btn_unauth_probe'), false, () => {
          this.runUnauthProbe();
        })
        Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 48, right: DesignTokens.SPACE_MD })

        this.ActionRow($r('sys.symbol.magnifyingglass'), $r('sys.color.brand'), $r('app.string.diag_btn_m02_home'), false, () => {
          this.runM02StructureInspect(PKU_BBS_HOME_URL);
        })
        Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 48, right: DesignTokens.SPACE_MD })

        this.ActionRow($r('sys.symbol.doc_plaintext'), $r('sys.color.brand'), $r('app.string.diag_btn_m20_spike'), false, () => {
          this.runM20Spike();
        })
        Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 48, right: DesignTokens.SPACE_MD })

        this.ActionRow($r('sys.symbol.trash'), $r('sys.color.alert'), $r('app.string.diag_btn_logout'), true, () => {
          this.logoutAndClear();
        })
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .borderRadius(DesignTokens.RADIUS_CARD)

      if (this.actionFeedback !== '') {
        Text(this.actionFeedback)
          .fontSize(12)
          .fontColor($r('sys.color.brand'))
          .padding({ left: 6, right: 6 })
          .width('100%')
      }

      if (this.probeSummary.length > 0 || this.unauthSummary.length > 0 ||
        this.m02Summary.length > 0 || this.m20Summary.length > 0) {
        Column({ space: DesignTokens.SPACE_SM }) {
          if (this.probeSummary.length > 0) {
            this.ResultBlock($r('app.string.diag_probe_result_title'), this.probeSummary)
          }
          if (this.unauthSummary.length > 0) {
            this.ResultBlock($r('app.string.diag_unauth_result_title'), this.unauthSummary)
          }
          if (this.m02Summary.length > 0) {
            this.ResultBlock($r('app.string.diag_m02_result_title'), this.m02Summary)
          }
          if (this.m20Summary.length > 0) {
            this.ResultBlock($r('app.string.diag_m20_result_title'), this.m20Summary)
          }
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)
      }

      if (this.m02SamplePaths.length > 0) {
        Column({ space: DesignTokens.SPACE_SM }) {
          Text($r('app.string.diag_m02_follow_label'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')

          ForEach(this.m02SamplePaths, (samplePath: string) => {
            Button(samplePath, { type: ButtonType.Capsule })
              .width('100%')
              .height(42)
              .fontSize(12)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .fontColor($r('sys.color.brand'))
              .onClick(() => {
                const resolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, samplePath);
                if (resolved !== null) {
                  this.runM02StructureInspect(resolved);
                }
              })
          }, (samplePath: string) => samplePath)
        }
        .width('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)
      }
    }
    .width('100%')
  }
}
