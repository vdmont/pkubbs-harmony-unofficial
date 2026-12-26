import { DesignTokens } from '../theme/DesignTokens';

@Component
export struct UnofficialBanner {
  @Prop message: ResourceStr = '';
  @Prop isWarning: boolean = false;
  @Prop compact: boolean = false;

  build() {
    Row({ space: DesignTokens.SPACE_SM }) {
      SymbolGlyph(this.isWarning ? $r('sys.symbol.exclamationmark_triangle') : $r('sys.symbol.info_circle'))
        .fontSize(this.compact ? 14 : 16)
        .fontColor([this.isWarning ? $r('sys.color.alert') : $r('sys.color.warning')])

      Text(this.message)
        .fontSize(this.compact ? 12 : 13)
        .fontColor(this.isWarning ? $r('sys.color.alert') : $r('sys.color.font_secondary'))
        .fontWeight(FontWeight.Medium)
        .lineHeight(this.compact ? 16 : 18)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({
      left: DesignTokens.SPACE_MD,
      right: DesignTokens.SPACE_MD,
      top: this.compact ? 8 : 12,
      bottom: this.compact ? 8 : 12
    })
    .backgroundColor(this.compact ? $r('sys.color.comp_background_tertiary') : $r('sys.color.comp_background_list_card'))
    .borderRadius(this.compact ? 0 : DesignTokens.RADIUS_CONTROL)
    .accessibilityDescription('Unofficial third-party client notice')
  }
}
