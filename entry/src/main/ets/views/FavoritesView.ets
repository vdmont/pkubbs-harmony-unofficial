import {
  APP_STORAGE_FAVORITES_VERSION,
  APP_STORAGE_FONT_SCALE,
  BoardInfo,
  FavoriteBoardRecord,
  FavoriteThreadRecord,
  FontScaleLevel,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

@Component
export struct FavoritesView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_FAVORITES_VERSION) @Watch('reloadFavorites') favVersion: number = 0;
  @State activeSegment: number = 0;
  @State threads: FavoriteThreadRecord[] = [];
  @State boards: FavoriteBoardRecord[] = [];
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};

  aboutToAppear(): void {
    this.reloadFavorites();
  }

  private async reloadFavorites(): Promise<void> {
    this.threads = await AppServices.favoritesStore.listThreads();
    this.boards = await AppServices.favoritesStore.listBoards();
  }

  private async removeThread(detailPath: string): Promise<void> {
    await AppServices.favoritesStore.removeThread(detailPath);
    AppServices.bumpFavoritesVersion();
  }

  private async removeBoard(slug: string): Promise<void> {
    await AppServices.favoritesStore.removeBoard(slug);
    AppServices.bumpFavoritesVersion();
  }

  @Builder
  private SegmentPill(label: ResourceStr, index: number) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
      .fontWeight(this.activeSegment === index ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.activeSegment === index ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.activeSegment === index ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.activeSegment = index;
      })
  }

  build() {
    Scroll() {
      Column({ space: DesignTokens.CARD_GAP }) {
        Text($r('app.string.tab_favorites'))
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')
          .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        Row({ space: 4 }) {
          this.SegmentPill($r('app.string.fav_tab_threads'), 0)
          this.SegmentPill($r('app.string.fav_tab_boards'), 1)
        }
        .width('100%')
        .padding(4)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(DesignTokens.RADIUS_CAPSULE)

        if (this.activeSegment === 0) {
          Column() {
            if (this.threads.length === 0) {
              Text($r('app.string.fav_empty_threads'))
                .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(20)
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.threads, (item: FavoriteThreadRecord, index: number) => {
                Column() {
                  Row({ space: DesignTokens.CARD_GAP }) {
                    Column({ space: 4 }) {
                      Text(item.title)
                        .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .lineHeight(DesignTokens.scaledFont(21, this.fontScale))
                        .width('100%')

                      Row({ space: DesignTokens.SPACE_SM }) {
                        if (item.boardName.length > 0 || item.boardSlug.length > 0) {
                          Text(item.boardName.length > 0 ? item.boardName : item.boardSlug)
                            .fontSize(11)
                            .fontColor($r('sys.color.brand'))
                        }
                        if (item.author.length > 0) {
                          Text(item.author)
                            .fontSize(11)
                            .fontColor($r('sys.color.font_tertiary'))
                        }
                      }
                      .width('100%')
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                    .onClick(() => {
                      this.onOpenThread({
                        id: item.detailPath,
                        boardId: item.boardSlug,
                        boardName: item.boardName,
                        title: item.title,
                        author: item.author,
                        replyCount: 0,
                        updatedAt: '',
                        pinned: false,
                        detailPath: item.detailPath
                      });
                    })

                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.trash'))
                        .fontSize(17)
                        .fontColor([$r('sys.color.icon_secondary')])
                    }
                    .width(36)
                    .height(36)
                    .backgroundColor(Color.Transparent)
                    .accessibilityText($r('app.string.fav_action_remove'))
                    .onClick(() => {
                      this.removeThread(item.detailPath);
                    })
                  }
                  .width('100%')
                  .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_SM, top: 12, bottom: 12 })

                  if (index < this.threads.length - 1) {
                    Divider()
                      .color($r('sys.color.comp_divider'))
                      .strokeWidth(0.5)
                      .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                  }
                }
                .width('100%')
              }, (item: FavoriteThreadRecord) => item.detailPath)
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        } else {
          Column() {
            if (this.boards.length === 0) {
              Text($r('app.string.fav_empty_boards'))
                .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(20)
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.boards, (board: FavoriteBoardRecord, index: number) => {
                Column() {
                  Row({ space: DesignTokens.CARD_GAP }) {
                    Column({ space: 2 }) {
                      Text(board.name.length > 0 ? board.name : board.slug)
                        .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .width('100%')
                      Text(board.slug)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_tertiary'))
                        .width('100%')
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                    .onClick(() => {
                      this.onOpenBoard({
                        id: board.slug,
                        slug: board.slug,
                        name: board.name,
                        zoneId: '',
                        zoneName: board.zoneName,
                        description: ''
                      });
                    })

                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.trash'))
                        .fontSize(17)
                        .fontColor([$r('sys.color.icon_secondary')])
                    }
                    .width(36)
                    .height(36)
                    .backgroundColor(Color.Transparent)
                    .accessibilityText($r('app.string.fav_action_remove'))
                    .onClick(() => {
                      this.removeBoard(board.slug);
                    })
                  }
                  .width('100%')
                  .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_SM, top: 12, bottom: 12 })

                  if (index < this.boards.length - 1) {
                    Divider()
                      .color($r('sys.color.comp_divider'))
                      .strokeWidth(0.5)
                      .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                  }
                }
                .width('100%')
              }, (board: FavoriteBoardRecord) => board.slug)
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }

        Text($r('app.string.fav_local_note'))
          .fontSize(12)
          .fontColor($r('sys.color.font_tertiary'))
          .width('100%')
          .padding({ left: 8, right: 8 })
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
