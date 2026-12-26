import {
  APP_STORAGE_FONT_SCALE,
  FontScaleLevel,
  M02StructureReport,
  SafeLogger
} from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { ThreadRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';

@Component
export struct ThreadPreviewPage {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @Prop threadParam: ThreadRouteParam = {
    detailPath: '',
    title: '',
    boardSlug: '',
    boardName: '',
    author: '',
    replyCount: 0
  };
  @State isInspecting: boolean = false;
  @State inspectStatus: ResourceStr | string = '';
  @State inspectSummary: string = '';
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.runM02cInspect();
  }

  private async runM02cInspect(): Promise<void> {
    if (this.isInspecting || this.threadParam.detailPath.length === 0) {
      return;
    }
    const targetUrl: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, this.threadParam.detailPath);
    if (targetUrl === null) {
      return;
    }
    this.isInspecting = true;
    this.inspectStatus = $r('app.string.thread_preview_inspect_busy');
    try {
      const report: M02StructureReport = await AppServices.bbsHttpClient.inspectStructure(targetUrl);
      this.inspectStatus = $r('app.string.thread_preview_inspect_done');
      this.inspectSummary =
        `HTTP ${report.statusCode} | ${report.finalSanitizedUrl} | ${report.bodyByteLength}B\n` +
        `Nuxt: ${report.hasNuxtData} (${report.nuxtDataByteLength}B) | Keys: ${report.nuxtTopKeys.length}\n` +
        `Landmarks: ${report.landmarkContainers.length} | Skeletons: ${report.skeletonLines.length}`;
    } catch (err) {
      SafeLogger.warn(`ThreadPreviewPage M0.2c inspect warning: ${String(err)}`);
      this.inspectStatus = $r('app.string.error_load_failed');
    } finally {
      this.isInspecting = false;
    }
  }

  build() {
    Column() {
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })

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

        Text($r('app.string.thread_preview_title'))
          .fontSize(DesignTokens.scaledFont(17, this.fontScale))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      Scroll() {
        Column({ space: DesignTokens.CARD_GAP }) {
          Column({ space: DesignTokens.SPACE_SM }) {
            if (this.threadParam.boardName.length > 0 || this.threadParam.boardSlug.length > 0) {
              Text(this.threadParam.boardName.length > 0 ? this.threadParam.boardName : this.threadParam.boardSlug)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)
            }

            Text(this.threadParam.title)
              .fontSize(DesignTokens.scaledFont(18, this.fontScale))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .lineHeight(DesignTokens.scaledFont(26, this.fontScale))
              .width('100%')

            Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5)

            Row({ space: DesignTokens.SPACE_XS }) {
              Text($r('app.string.thread_preview_author_label'))
                .fontSize(12)
                .fontColor($r('sys.color.font_tertiary'))
              if (this.threadParam.author.length > 0) {
                Text(this.threadParam.author)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              } else {
                Text($r('app.string.thread_preview_unknown_author'))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_tertiary'))
              }
            }
            .width('100%')

            Row({ space: DesignTokens.SPACE_XS }) {
              Text($r('app.string.thread_preview_path_label'))
                .fontSize(12)
                .fontColor($r('sys.color.font_tertiary'))
              Text(this.threadParam.detailPath)
                .fontSize(12)
                .fontColor($r('sys.color.brand'))
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(DesignTokens.SPACE_MD)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)

          Column({ space: DesignTokens.SPACE_SM }) {
            Row({ space: DesignTokens.SPACE_SM }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(18)
                .fontColor([$r('sys.color.brand')])
              Text($r('app.string.thread_preview_m14_title'))
                .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
            }
            .width('100%')

            Text($r('app.string.thread_preview_m14_desc'))
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontColor($r('sys.color.font_secondary'))
              .lineHeight(DesignTokens.scaledFont(20, this.fontScale))
              .width('100%')

            if (this.inspectStatus !== '') {
              Text(this.inspectStatus)
                .fontSize(12)
                .fontColor($r('sys.color.brand'))
                .width('100%')
            }

            if (this.inspectSummary.length > 0) {
              Text(this.inspectSummary)
                .fontSize(11)
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(17)
                .width('100%')
                .padding(12)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(DesignTokens.RADIUS_CONTROL)
            }
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }
        .width('100%')
        .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
        .padding(DesignTokens.SPACE_MD)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
