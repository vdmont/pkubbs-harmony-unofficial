import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  BoardInfo,
  BoardThreadListPage,
  FontScaleLevel,
  SafeLogger,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { CachedDataResult } from '@pkubbs/bbs_datasource';
import { BoardRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';

const REFRESH_COOLDOWN_MS: number = 3000;

@Component
export struct BoardThreadsPage {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @Prop boardParam: BoardRouteParam = { slug: '', name: '', description: '' };
  @State boardInfo: BoardInfo | null = null;
  @State threads: ThreadSummary[] = [];
  @State currentPage: number = 1;
  @State totalPages: number = 1;
  @State hasMore: boolean = false;
  @State isFavorited: boolean = false;
  @State isLoading: boolean = false;
  @State isLoadingMore: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  private lastRefreshAt: number = 0;
  onBack: () => void = () => {};
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.syncFavoriteState();
    this.loadInitialWithCache();
  }

  private applyBoardPage(res: BoardThreadListPage, replace: boolean): void {
    this.boardInfo = res.board;
    this.currentPage = res.currentPage;
    this.totalPages = res.totalPages;
    this.hasMore = res.hasMore;
    if (replace) {
      this.threads = res.threads;
    } else {
      const seen: Set<string> = new Set<string>();
      const merged: ThreadSummary[] = [];
      for (let i = 0; i < this.threads.length; i++) {
        seen.add(this.threads[i].detailPath);
        merged.push(this.threads[i]);
      }
      for (let i = 0; i < res.threads.length; i++) {
        if (!seen.has(res.threads[i].detailPath)) {
          seen.add(res.threads[i].detailPath);
          merged.push(res.threads[i]);
        }
      }
      this.threads = merged;
    }
  }

  private async loadInitialWithCache(): Promise<void> {
    if (this.boardParam.slug.length === 0) {
      return;
    }
    const cached: CachedDataResult<BoardThreadListPage> | null =
      await AppServices.bbsRepository.getCachedBoardThreadListPage(this.boardParam.slug, 1);
    if (cached !== null) {
      this.applyBoardPage(cached.data, true);
      if (cached.isFresh) {
        return;
      }
      await this.loadPage(1, true, false);
      return;
    }
    await this.loadPage(1, true, false);
  }

  private async syncFavoriteState(): Promise<void> {
    if (this.boardParam.slug.length === 0) {
      return;
    }
    this.isFavorited = await AppServices.favoritesStore.isBoardFavorited(this.boardParam.slug);
  }

  private async toggleFavorite(): Promise<void> {
    if (this.boardParam.slug.length === 0) {
      return;
    }
    const saved: boolean = await AppServices.favoritesStore.toggleBoard({
      slug: this.boardParam.slug,
      name: this.displayBoardName(),
      zoneName: this.boardInfo !== null ? this.boardInfo.zoneName : '',
      savedAt: Date.now()
    });
    this.isFavorited = saved;
    AppServices.bumpFavoritesVersion();
  }

  private async loadPage(page: number, replace: boolean, forceRefresh: boolean): Promise<void> {
    if (replace) {
      if (this.isLoading) {
        return;
      }
      const now: number = Date.now();
      if (forceRefresh && this.threads.length > 0 && now - this.lastRefreshAt < REFRESH_COOLDOWN_MS) {
        return;
      }
      this.isLoading = true;
      this.lastRefreshAt = now;
    } else {
      if (this.isLoadingMore || this.isLoading || !this.hasMore) {
        return;
      }
      this.isLoadingMore = true;
    }
    this.errorMessage = '';
    this.sessionExpired = false;
    try {
      const res: BoardThreadListPage =
        await AppServices.bbsRepository.getBoardThreadListPage(this.boardParam.slug, page, forceRefresh);
      this.applyBoardPage(res, replace);
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`BoardThreadsPage load failed: ${String(err)}`);
        this.errorMessage = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoading = false;
      this.isLoadingMore = false;
    }
  }

  private displayBoardName(): string {
    if (this.boardInfo !== null && this.boardInfo.name.length > 0) {
      return this.boardInfo.name;
    }
    return this.boardParam.name.length > 0 ? this.boardParam.name : this.boardParam.slug;
  }

  @Builder
  private ThreadRow(item: ThreadSummary, index: number) {
    Column() {
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          if (item.pinned) {
            Text($r('app.string.board_pinned_badge'))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_on_primary'))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor($r('sys.color.brand'))
              .borderRadius(4)
          }
          Text(item.title)
            .fontSize(DesignTokens.scaledFont(15, this.fontScale))
            .fontWeight(item.pinned ? FontWeight.Medium : FontWeight.Regular)
            .fontColor($r('sys.color.font_primary'))
            .lineHeight(DesignTokens.scaledFont(22, this.fontScale))
            .layoutWeight(1)
          if (item.hasAttachment === true) {
            SymbolGlyph($r('sys.symbol.paperclip'))
              .fontSize(14)
              .fontColor([$r('sys.color.icon_secondary')])
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Row({ space: DesignTokens.SPACE_SM }) {
          if (item.author.length > 0) {
            Text(item.author)
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
              .maxLines(1)
          }
          if (item.updatedAt.length > 0) {
            Text(item.updatedAt)
              .fontSize(11)
              .fontColor($r('sys.color.font_tertiary'))
              .maxLines(1)
          }
          Blank()
          if (item.replyCount > 0) {
            Row({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(12)
                .fontColor([$r('sys.color.icon_secondary')])
              Text(`${item.replyCount}`)
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
            }
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        top: 12,
        bottom: 12
      })
      .onClick(() => {
        this.onOpenThread(item);
      })

      if (index < this.threads.length - 1) {
        Divider()
          .color($r('sys.color.comp_divider'))
          .strokeWidth(0.5)
          .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })

      // Native top bar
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

        Column({ space: 1 }) {
          Text(this.displayBoardName())
            .fontSize(DesignTokens.scaledFont(17, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.boardParam.slug)
            .fontSize(11)
            .fontColor($r('sys.color.font_tertiary'))
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.isFavorited ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
            .fontSize(19)
            .fontColor([this.isFavorited ? $r('sys.color.warning') : $r('sys.color.icon_primary')])
        }
        .width(40)
        .height(40)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .accessibilityText(this.isFavorited ? $r('app.string.fav_action_remove') : $r('app.string.fav_action_add'))
        .onClick(() => {
          this.toggleFavorite();
        })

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
          this.loadPage(1, true, true);
        })
      }
      .width('100%')
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      Scroll() {
        Column({ space: DesignTokens.CARD_GAP }) {
          if (this.boardInfo !== null &&
            (this.boardInfo.description.length > 0 || this.boardInfo.onlineCount !== undefined || this.boardInfo.articleCount !== undefined)) {
            Column({ space: 6 }) {
              if (this.boardInfo.description.length > 0) {
                Text(this.boardInfo.description)
                  .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                  .fontColor($r('sys.color.font_secondary'))
                  .lineHeight(DesignTokens.scaledFont(19, this.fontScale))
                  .width('100%')
              }
              Row({ space: DesignTokens.SPACE_MD }) {
                if (this.boardInfo.onlineCount !== undefined) {
                  Row({ space: 4 }) {
                    Text($r('app.string.board_meta_online'))
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                    Text(`${this.boardInfo.onlineCount}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('sys.color.brand'))
                  }
                }
                if (this.boardInfo.articleCount !== undefined) {
                  Row({ space: 4 }) {
                    Text($r('app.string.board_meta_articles'))
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                    Text(`${this.boardInfo.articleCount}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('sys.color.font_secondary'))
                  }
                }
              }
              .width('100%')
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }

          if (this.errorMessage !== '') {
            Column({ space: DesignTokens.SPACE_SM }) {
              Text(this.errorMessage)
                .fontSize(13)
                .fontColor($r('sys.color.alert'))
                .width('100%')
              Row({ space: DesignTokens.SPACE_SM }) {
                if (this.sessionExpired) {
                  Button($r('app.string.action_relogin'), { type: ButtonType.Capsule })
                    .height(36)
                    .fontSize(13)
                    .backgroundColor($r('sys.color.brand'))
                    .fontColor($r('sys.color.font_on_primary'))
                    .onClick(() => {
                      this.onRequireLogin();
                    })
                }
                Button($r('app.string.action_retry'), { type: ButtonType.Capsule })
                  .height(36)
                  .fontSize(13)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .fontColor($r('sys.color.font_primary'))
                  .onClick(() => {
                    this.loadPage(1, true, true);
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }

          Column() {
            if (this.threads.length === 0) {
              Text(this.isLoading ? $r('app.string.status_loading') : $r('app.string.board_threads_empty'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.threads, (item: ThreadSummary, index: number) => {
                this.ThreadRow(item, index)
              }, (item: ThreadSummary) => item.detailPath)
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)

          if (this.threads.length > 0) {
            Column({ space: DesignTokens.SPACE_SM }) {
              if (this.totalPages > 1) {
                Row({ space: 4 }) {
                  Text($r('app.string.board_page_prefix'))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_tertiary'))
                  Text(`${this.currentPage}`)
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                  Text($r('app.string.board_page_sep'))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_tertiary'))
                  Text(`${this.totalPages}`)
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                  Text($r('app.string.board_page_suffix'))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_tertiary'))
                }
              }

              if (this.hasMore) {
                Button(this.isLoadingMore ? $r('app.string.board_loading_more') : $r('app.string.board_load_more'),
                  { type: ButtonType.Capsule })
                  .width('100%')
                  .height(44)
                  .fontSize(14)
                  .backgroundColor($r('sys.color.comp_background_list_card'))
                  .fontColor($r('sys.color.brand'))
                  .onClick(() => {
                    this.loadPage(this.currentPage + 1, false, false);
                  })
              } else {
                Text($r('app.string.board_no_more'))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_tertiary'))
                  .padding(DesignTokens.SPACE_SM)
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
          }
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
