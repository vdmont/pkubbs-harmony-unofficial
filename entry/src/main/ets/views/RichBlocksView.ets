import { FontScaleLevel } from '@pkubbs/common_core';
import { InlineStyleSpan, PreviewBlock } from '@pkubbs/bbs_datasource';
import { DesignTokens } from '@pkubbs/common_ui';
import { KaTeXFormulaView } from './KaTeXFormulaView';

function hasMathSpan(spans: InlineStyleSpan[]): boolean {
  for (let i = 0; i < spans.length; i++) {
    if (spans[i].math || (spans[i].mathHtml !== undefined && (spans[i].mathHtml as string).length > 0)) {
      return true;
    }
  }
  return false;
}

function effectiveSpanColor(span: InlineStyleSpan, isDark: boolean): ResourceColor {
  if (span.color.length > 0) {
    if (isDark && span.bgColor.length === 0 && span.color.toLowerCase() === '#000000') {
      return '#E6E6E6';
    }
    return span.color;
  }
  if (span.linkUrl.length > 0 || span.code) {
    return $r('sys.color.brand');
  }
  return $r('sys.color.font_primary');
}

function effectiveSpanDecoration(span: InlineStyleSpan): TextDecorationType {
  if (span.underline || span.linkUrl.length > 0) {
    return TextDecorationType.Underline;
  }
  if (span.strike) {
    return TextDecorationType.LineThrough;
  }
  return TextDecorationType.None;
}

/**
 * Shared rich-content renderer for both ThreadDetailPage and ComposePage Preview.
 * Uses native ArkUI Text/Span for standard formatting & ANSI colors, and sandboxed
 * offline KaTeXFormulaView (Option L1) strictly for inline `$...$` and block `$$...$$` math.
 */
@Component
export struct RichBlocksView {
  @Prop blocks: PreviewBlock[] = [];
  @Prop fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @Prop isDark: boolean = false;
  @Prop showImagePlaceholders: boolean = false;
  @Prop baseFontSize: number = 15;
  onTapContent: (event: ClickEvent) => void = () => {};
  onTapLink: (url: string) => void = () => {};

  @Builder
  private StyledTextLine(spans: InlineStyleSpan[], sizeVp: number, lineHeightVp: number) {
    Text() {
      ForEach(spans, (sp: InlineStyleSpan, idx: number) => {
        Span(sp.text)
          .fontWeight(sp.bold ? FontWeight.Bold : FontWeight.Regular)
          .fontStyle(sp.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontFamily(sp.code ? 'monospace' : 'sans-serif')
          .fontColor(effectiveSpanColor(sp, this.isDark))
          .textBackgroundStyle(sp.bgColor.length > 0
            ? { color: sp.bgColor, radius: 3 }
            : (sp.code
              ? { color: this.isDark ? '#24FFFFFF' : '#12000000', radius: 4 }
              : { color: Color.Transparent }))
          .decoration({
            type: effectiveSpanDecoration(sp),
            color: effectiveSpanColor(sp, this.isDark)
          })
          .onClick(() => {
            if (sp.linkUrl.length > 0) {
              this.onTapLink(sp.linkUrl);
            }
          })
      }, (sp: InlineStyleSpan, idx: number) =>
        `${idx}_${sp.bold ? 1 : 0}_${sp.italic ? 1 : 0}_${sp.underline ? 1 : 0}_${sp.strike ? 1 : 0}_${sp.code ? 1 : 0}_${sp.color}_${sp.bgColor}_${sp.text.length}`)
    }
    .fontSize(DesignTokens.scaledFont(sizeVp, this.fontScale))
    .lineHeight(DesignTokens.scaledFont(lineHeightVp, this.fontScale))
    .fontColor($r('sys.color.font_primary'))
    .width('100%')
    .copyOption(CopyOptions.LocalDevice)
    .onClick((event: ClickEvent) => {
      this.onTapContent(event);
    })
  }

  build() {
    Column({ space: 6 }) {
      ForEach(this.blocks, (block: PreviewBlock, bIdx: number) => {
        if (block.kind === 'blank') {
          Column()
            .width('100%')
            .height(6)
        } else if (block.kind === 'paragraph') {
          if (hasMathSpan(block.spans)) {
            KaTeXFormulaView({
              mode: 'inline',
              latex: '',
              segmentsJson: JSON.stringify(block.spans),
              fontSize: DesignTokens.scaledFont(this.baseFontSize, this.fontScale),
              isDark: this.isDark
            })
              .onClick((event: ClickEvent) => {
                this.onTapContent(event);
              })
          } else {
            this.StyledTextLine(block.spans, this.baseFontSize, this.baseFontSize + 9)
          }
        } else if (block.kind === 'math_block') {
          Column() {
            KaTeXFormulaView({
              mode: 'block',
              latex: block.rawText,
              katexHtml: block.mathHtml ?? '',
              segmentsJson: '',
              fontSize: DesignTokens.scaledFont(this.baseFontSize, this.fontScale),
              isDark: this.isDark
            })
          }
          .width('100%')
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(10)
          .onClick((event: ClickEvent) => {
            this.onTapContent(event);
          })
        } else if (block.kind === 'blockquote') {
          Column({ space: 4 }) {
            ForEach(block.quoteLines, (qLine: InlineStyleSpan[], qIdx: number) => {
              if (hasMathSpan(qLine)) {
                KaTeXFormulaView({
                  mode: 'inline',
                  latex: '',
                  segmentsJson: JSON.stringify(qLine),
                  fontSize: DesignTokens.scaledFont(this.baseFontSize - 1, this.fontScale),
                  isDark: this.isDark
                })
              } else {
                this.StyledTextLine(qLine, this.baseFontSize - 1, this.baseFontSize + 7)
              }
            }, (qLine: InlineStyleSpan[], qIdx: number) => `${bIdx}_q_${qIdx}_${qLine.length}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .border({ width: { left: 3 }, color: $r('sys.color.brand') })
          .borderRadius({ topRight: 10, bottomRight: 10, topLeft: 2, bottomLeft: 2 })
          .onClick((event: ClickEvent) => {
            this.onTapContent(event);
          })
        } else if (block.kind === 'code_block') {
          Column({ space: 4 }) {
            if (block.codeLang.length > 0) {
              Text(block.codeLang)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_tertiary'))
                .width('100%')
            }
            Scroll() {
              Text(block.rawText)
                .fontSize(DesignTokens.scaledFont(12.5, this.fontScale))
                .fontFamily('monospace')
                .fontColor($r('sys.color.font_primary'))
                .lineHeight(DesignTokens.scaledFont(19, this.fontScale))
                .copyOption(CopyOptions.LocalDevice)
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 12, right: 12, top: 9, bottom: 9 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(10)
          .onClick((event: ClickEvent) => {
            this.onTapContent(event);
          })
        } else if (block.kind === 'image' && this.showImagePlaceholders) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.picture'))
              .fontSize(14)
              .fontColor([$r('sys.color.brand')])
            Text(block.imageAlt.length > 0 ? block.imageAlt : block.imageUrl)
              .fontSize(12)
              .fontColor($r('sys.color.brand'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 7, bottom: 7 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(8)
        }
      }, (block: PreviewBlock, bIdx: number) =>
        `${bIdx}_${block.kind}_${block.rawText.length}_${(block.mathHtml ?? '').length}_${block.spans.length}_${block.quoteLines.length}_${this.isDark ? 1 : 0}_${this.fontScale}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
