import {
  APP_STORAGE_DISCLAIMER_VERSION,
  APP_STORAGE_FONT_SCALE,
  CURRENT_DISCLAIMER_VERSION,
  FontScaleLevel
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

@Component
export struct DisclaimerView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  onAccepted: () => void = () => {};

  private async acceptDisclaimer(): Promise<void> {
    await AppServices.preferencesStore.setDisclaimerAcceptedVersion(CURRENT_DISCLAIMER_VERSION);
    AppStorage.setOrCreate(APP_STORAGE_DISCLAIMER_VERSION, CURRENT_DISCLAIMER_VERSION);
    this.onAccepted();
  }

  @Builder
  private NoticeRow(symbol: Resource, tint: ResourceColor, body: ResourceStr) {
    Row({ space: DesignTokens.CARD_GAP }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(symbol)
          .fontSize(20)
          .fontColor([tint])
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .backgroundColor($r('sys.color.comp_background_tertiary'))

      Text(body)
        .fontSize(DesignTokens.scaledFont(14, this.fontScale))
        .fontColor($r('sys.color.font_primary'))
        .lineHeight(DesignTokens.scaledFont(21, this.fontScale))
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({
      top: 14,
      bottom: 14,
      left: DesignTokens.SPACE_MD,
      right: DesignTokens.SPACE_MD
    })
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: DesignTokens.SPACE_MD }) {
          Column({ space: DesignTokens.CARD_GAP }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(34)
                .fontColor([$r('sys.color.brand')])
            }
            .width(68)
            .height(68)
            .borderRadius(34)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            Text($r('app.string.disclaimer_title'))
              .fontSize(DesignTokens.scaledFont(26, this.fontScale))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .textAlign(TextAlign.Center)

            UnofficialBanner({
              message: $r('app.string.unofficial_badge'),
              isWarning: false,
              compact: false
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .margin({ top: DesignTokens.SPACE_LG })

          Column() {
            this.NoticeRow(
              $r('sys.symbol.exclamationmark_triangle'),
              $r('sys.color.warning'),
              $r('app.string.disclaimer_body_affiliation')
            )
            Divider()
              .color($r('sys.color.comp_divider'))
              .strokeWidth(0.5)
              .margin({ left: 64, right: DesignTokens.SPACE_MD })
            this.NoticeRow(
              $r('sys.symbol.checkmark_circle_fill'),
              $r('sys.color.brand'),
              $r('app.string.disclaimer_body_privacy')
            )
            Divider()
              .color($r('sys.color.comp_divider'))
              .strokeWidth(0.5)
              .margin({ left: 64, right: DesignTokens.SPACE_MD })
            this.NoticeRow(
              $r('sys.symbol.doc_plaintext'),
              $r('sys.color.icon_secondary'),
              $r('app.string.disclaimer_body_license')
            )
          }
          .width('100%')
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }
        .width('100%')
        .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, bottom: DesignTokens.SPACE_LG })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Column() {
        Button($r('app.string.disclaimer_accept_btn'), { type: ButtonType.Capsule })
          .width('100%')
          .height(DesignTokens.MIN_TOUCH_TARGET)
          .fontSize(DesignTokens.scaledFont(16, this.fontScale))
          .fontWeight(FontWeight.Medium)
          .backgroundColor($r('sys.color.brand'))
          .fontColor($r('sys.color.font_on_primary'))
          .accessibilityText($r('app.string.disclaimer_accept_btn'))
          .onClick(() => {
            this.acceptDisclaimer();
          })
      }
      .width('100%')
      .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: DesignTokens.SPACE_SM, bottom: DesignTokens.SPACE_LG })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
