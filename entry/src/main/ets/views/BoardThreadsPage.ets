import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_FEED,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BOARD_SORT,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FEED_REFRESH_VERSION,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  BoardFeedMode,
  BoardInfo,
  BoardSortMode,
  BoardThreadListPage,
  BreakpointHelper,
  BreakpointType,
  FontScaleLevel,
  SafeLogger,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { CachedDataResult } from '@pkubbs/bbs_datasource';
import { BoardRouteParam, ComposeRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';

const REFRESH_COOLDOWN_MS: number = 3000;
const AUTO_LOAD_DEBOUNCE_MS: number = 450;
const HOT_WARM_MAX_PAGE: number = 3;

interface IndexedThread {
  item: ThreadSummary;
  origIndex: number;
}

@Component
export struct BoardThreadsPage {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
  @StorageLink(APP_STORAGE_BOARD_SORT) sortMode: BoardSortMode = BoardSortMode.TIME;
  @StorageLink(APP_STORAGE_BOARD_FEED) feedMode: BoardFeedMode = BoardFeedMode.CONTINUOUS;
  @StorageProp(APP_STORAGE_FEED_REFRESH_VERSION) @Watch('onExternalRefresh') feedRefreshVersion: number = 0;
  @Prop boardParam: BoardRouteParam = { slug: '', name: '', description: '' };
  @State boardInfo: BoardInfo | null = null;
  @State threads: ThreadSummary[] = [];
  @State currentPage: number = 1;
  @State totalPages: number = 1;
  @State hasMore: boolean = false;
  @State isFavorited: boolean = false;
  @State isLoading: boolean = false;
  @State isLoadingMore: boolean = false;
  @State isWarmingHot: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  private listScroller: Scroller = new Scroller();
  private lastRefreshAt: number = 0;
  private lastAutoLoadAt: number = 0;
  onBack: () => void = () => {};
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onOpenCompose: (param: ComposeRouteParam) => void = () => {};
  onRequireLogin: () => void = () => {};

  private onExternalRefresh(): void {
    if (this.boardParam.slug.length > 0 && this.feedRefreshVersion > 0) {
      this.lastRefreshAt = 0;
      this.loadPage(1, true, true);
    }
  }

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
        if (this.sortMode === BoardSortMode.HOT && this.feedMode === BoardFeedMode.CONTINUOUS &&
          this.currentPage === 1 && this.hasMore) {
          this.warmHotPages();
        }
        return;
      }
      await this.loadPage(1, true, false);
      if (this.sortMode === BoardSortMode.HOT && this.feedMode === BoardFeedMode.CONTINUOUS &&
        this.currentPage === 1 && this.hasMore) {
        this.warmHotPages();
      }
      return;
    }
    await this.loadPage(1, true, false);
    if (this.sortMode === BoardSortMode.HOT && this.feedMode === BoardFeedMode.CONTINUOUS &&
      this.currentPage === 1 && this.hasMore) {
      this.warmHotPages();
    }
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
    // Best-effort sync to PKU BBS server favorites without breaking offline local favorites
    try {
      await AppServices.bbsRepository.toggleServerFavoriteBoard(this.boardParam.slug, saved);
    } catch (err) {
      SafeLogger.warn(`Server favorite toggle sync skipped: ${String(err)}`);
    }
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

  private async warmHotPages(): Promise<void> {
    if (this.isWarmingHot || this.feedMode !== BoardFeedMode.CONTINUOUS) {
      return;
    }
    this.isWarmingHot = true;
    try {
      while (this.feedMode === BoardFeedMode.CONTINUOUS && this.sortMode === BoardSortMode.HOT &&
        this.hasMore && this.currentPage < HOT_WARM_MAX_PAGE && this.errorMessage === '') {
        await this.loadPage(this.currentPage + 1, false, false);
      }
    } finally {
      this.isWarmingHot = false;
    }
  }

  private async loadNextPageAuto(): Promise<void> {
    if (this.feedMode !== BoardFeedMode.CONTINUOUS || this.threads.length === 0 ||
      !this.hasMore || this.isLoading || this.isLoadingMore || this.isWarmingHot || this.errorMessage !== '') {
      return;
    }
    const now: number = Date.now();
    if (now - this.lastAutoLoadAt < AUTO_LOAD_DEBOUNCE_MS) {
      return;
    }
    this.lastAutoLoadAt = now;
    await this.loadPage(this.currentPage + 1, false, false);
  }

  private async setSortMode(mode: BoardSortMode): Promise<void> {
    if (this.sortMode === mode) {
      return;
    }
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.sortMode = mode;
    });
    await AppServices.preferencesStore.setBoardSortMode(mode);
    if (mode === BoardSortMode.HOT && this.feedMode === BoardFeedMode.CONTINUOUS &&
      this.currentPage === 1 && this.hasMore) {
      this.warmHotPages();
    }
  }

  private async setFeedMode(mode: BoardFeedMode): Promise<void> {
    if (this.feedMode === mode) {
      return;
    }
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.feedMode = mode;
    });
    await AppServices.preferencesStore.setBoardFeedMode(mode);
    if (mode === BoardFeedMode.PAGED) {
      this.lastAutoLoadAt = 0;
      await this.loadPage(1, true, false);
      this.listScroller.scrollToIndex(0);
    } else if (this.sortMode === BoardSortMode.HOT && this.currentPage === 1 && this.hasMore) {
      this.warmHotPages();
    }
  }

  private async goToPaged(targetPage: number): Promise<void> {
    if (targetPage < 1 || this.isLoading) {
      return;
    }
    await this.loadPage(targetPage, true, false);
    this.listScroller.scrollToIndex(0);
  }

  private displayThreads(): ThreadSummary[] {
    if (this.sortMode === BoardSortMode.TIME) {
      return this.threads;
    }
    const indexed: IndexedThread[] = [];
    for (let i = 0; i < this.threads.length; i++) {
      indexed.push({ item: this.threads[i], origIndex: i });
    }
    indexed.sort((a: IndexedThread, b: IndexedThread): number => {
      const diff: number = b.item.replyCount - a.item.replyCount;
      if (diff !== 0) {
        return diff;
      }
      return a.origIndex - b.origIndex;
    });
    const out: ThreadSummary[] = [];
    for (let i = 0; i < indexed.length; i++) {
      out.push(indexed[i].item);
    }
    return out;
  }

  private displayBoardName(): string {
    const raw: string = (this.boardInfo !== null && this.boardInfo.name.length > 0)
      ? this.boardInfo.name
      : (this.boardParam.name.length > 0 ? this.boardParam.name : this.boardParam.slug);
    return AppServices.boardLocaleService.localizeBoard(this.boardParam.slug, raw, this.effectiveLang);
  }

  @Builder
  private ThreadCard(item: ThreadSummary) {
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
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.message'))
              .fontSize(12)
              .fontColor([this.sortMode === BoardSortMode.HOT
                ? $r('sys.color.brand')
                : $r('sys.color.icon_secondary')])
            Text(`${item.replyCount}`)
              .fontSize(11)
              .fontWeight(this.sortMode === BoardSortMode.HOT ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.sortMode === BoardSortMode.HOT
                ? $r('sys.color.brand')
                : $r('sys.color.font_tertiary'))
          }
          .padding(this.sortMode === BoardSortMode.HOT
            ? { left: 7, right: 7, top: 2, bottom: 2 }
            : { left: 0, right: 0, top: 0, bottom: 0 })
          .backgroundColor(this.sortMode === BoardSortMode.HOT
            ? $r('sys.color.comp_background_tertiary')
            : Color.Transparent)
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
        }
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: BreakpointHelper.maxReadWidthVp(this.currentBreakpoint) })
    .padding({
      left: DesignTokens.SPACE_MD,
      right: DesignTokens.SPACE_MD,
      top: 12,
      bottom: 12
    })
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .borderRadius(DesignTokens.RADIUS_CONTROL)
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.onOpenThread(item);
    })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        UnofficialBanner({
          message: $r('app.string.unofficial_banner_short'),
          isWarning: false,
          compact: true
        })

        // Native top bar
        Row({ space: 6 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(20)
              .fontColor([$r('sys.color.icon_primary')])
          }
          .width(38)
          .height(38)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_back'))
          .keyboardShortcut(FunctionKey.ESC, [], () => {
            this.onBack();
          })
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
            if (!this.displayBoardName().trim().toLowerCase().includes(this.boardParam.slug.trim().toLowerCase())) {
              Text(this.boardParam.slug)
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
                .maxLines(1)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.sortMode === BoardSortMode.HOT ? $r('sys.symbol.flame_fill') : $r('sys.symbol.clock'))
              .fontSize(17)
              .fontColor([this.sortMode === BoardSortMode.HOT ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText(this.sortMode === BoardSortMode.HOT ? $r('app.string.board_sort_hot') : $r('app.string.board_sort_time'))
          .onClick(() => {
            this.setSortMode(this.sortMode === BoardSortMode.TIME ? BoardSortMode.HOT : BoardSortMode.TIME);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.feedMode === BoardFeedMode.PAGED ? $r('sys.symbol.rectangle_split_1x2') : $r('sys.symbol.list_bullet'))
              .fontSize(17)
              .fontColor([this.feedMode === BoardFeedMode.PAGED ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText(this.feedMode === BoardFeedMode.PAGED ? $r('app.string.board_feed_paged') : $r('app.string.board_feed_continuous'))
          .onClick(() => {
            this.setFeedMode(this.feedMode === BoardFeedMode.CONTINUOUS ? BoardFeedMode.PAGED : BoardFeedMode.CONTINUOUS);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.isFavorited ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
              .fontSize(18)
              .fontColor([this.isFavorited ? $r('sys.color.warning') : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText(this.isFavorited ? $r('app.string.fav_action_remove') : $r('app.string.fav_action_add'))
          .onClick(() => {
            this.toggleFavorite();
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(17)
              .fontColor([$r('sys.color.brand')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_refresh'))
          .keyboardShortcut('r', [ModifierKey.CTRL], () => {
            this.lastAutoLoadAt = 0;
            this.loadPage(1, true, true);
          })
          .keyboardShortcut(FunctionKey.F5, [], () => {
            this.lastAutoLoadAt = 0;
            this.loadPage(1, true, true);
          })
          .keyboardShortcut(FunctionKey.DPAD_LEFT, [ModifierKey.CTRL], () => {
            if (this.feedMode === BoardFeedMode.PAGED && this.currentPage > 1) {
              this.goToPaged(this.currentPage - 1);
            }
          })
          .keyboardShortcut(FunctionKey.DPAD_RIGHT, [ModifierKey.CTRL], () => {
            if (this.feedMode === BoardFeedMode.PAGED && this.hasMore) {
              this.goToPaged(this.currentPage + 1);
            } else if (this.feedMode === BoardFeedMode.CONTINUOUS && this.hasMore) {
              this.loadPage(this.currentPage + 1, false, false);
            }
          })
          .onClick(() => {
            this.lastAutoLoadAt = 0;
            this.loadPage(1, true, true);
          })
        }
        .width('100%')
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      // Virtualized continuous List with user-switchable Time/Hot ranking and Continuous/Paged mode
      List({ space: DesignTokens.SPACE_SM, scroller: this.listScroller }) {
        if (this.boardInfo !== null &&
          (this.boardInfo.description.length > 0 || this.boardInfo.onlineCount !== undefined || this.boardInfo.articleCount !== undefined)) {
          ListItem() {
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
            .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }
        }

        // Slim single-line status caption reflecting top-bar sort & feed icon toggles
        ListItem() {
          Row({ space: 6 }) {
            Text(this.sortMode === BoardSortMode.HOT ? $r('app.string.board_sort_hot') : $r('app.string.board_sort_time'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.sortMode === BoardSortMode.HOT ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
            Text('·')
              .fontSize(11)
              .fontColor($r('sys.color.font_tertiary'))
            Text(this.feedMode === BoardFeedMode.PAGED ? $r('app.string.board_feed_paged') : $r('app.string.board_feed_continuous'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.feedMode === BoardFeedMode.PAGED ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
            if (this.isWarmingHot) {
              Text('·')
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
              Text($r('app.string.board_hot_warming'))
                .fontSize(11)
                .fontColor($r('sys.color.brand'))
            } else if (this.feedMode === BoardFeedMode.CONTINUOUS && this.threads.length > 0) {
              Text('·')
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
              Row({ space: 0 }) {
                Text($r('app.string.board_loaded_count_prefix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
                Text(`${this.threads.length}`)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_secondary'))
                Text($r('app.string.board_loaded_count_suffix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
            } else if (this.feedMode === BoardFeedMode.PAGED && this.totalPages > 0) {
              Text('·')
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
              Row({ space: 2 }) {
                Text($r('app.string.board_page_prefix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
                Text(`${this.currentPage}`)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
                Text($r('app.string.board_page_sep'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
                Text(`${this.totalPages}`)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
                Text($r('app.string.board_page_suffix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        }

        if (this.errorMessage !== '') {
          ListItem() {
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
                    this.loadPage(this.feedMode === BoardFeedMode.PAGED ? this.currentPage : 1, true, true);
                  })
              }
              .width('100%')
            }
            .width('100%')
            .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }
        }

        if (this.threads.length === 0) {
          ListItem() {
            Text(this.isLoading ? $r('app.string.status_loading') : $r('app.string.board_threads_empty'))
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
              .textAlign(TextAlign.Center)
              .padding(DesignTokens.SPACE_LG)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
          }
        } else {
          ForEach(this.displayThreads(), (item: ThreadSummary) => {
            ListItem() {
              this.ThreadCard(item)
            }
          }, (item: ThreadSummary) => `${item.detailPath}_${this.sortMode}_${this.feedMode}`)

          ListItem() {
            if (this.feedMode === BoardFeedMode.CONTINUOUS) {
              Column({ space: DesignTokens.SPACE_SM }) {
                if (this.isLoadingMore || this.isWarmingHot) {
                  Text($r('app.string.board_auto_loading'))
                    .fontSize(12)
                    .fontColor($r('sys.color.brand'))
                    .padding(DesignTokens.SPACE_SM)
                } else if (this.hasMore) {
                  Button($r('app.string.board_load_more'), { type: ButtonType.Capsule })
                    .width('100%')
                    .height(42)
                    .fontSize(13)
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
              .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
              .alignItems(HorizontalAlign.Center)
            } else {
              Row({ space: DesignTokens.SPACE_SM }) {
                Button($r('app.string.board_prev_page'), { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(13)
                  .backgroundColor(this.currentPage > 1
                    ? $r('sys.color.comp_background_list_card')
                    : $r('sys.color.comp_background_tertiary'))
                  .fontColor(this.currentPage > 1 ? $r('sys.color.brand') : $r('sys.color.font_tertiary'))
                  .onClick(() => {
                    if (this.currentPage > 1) {
                      this.goToPaged(this.currentPage - 1);
                    }
                  })

                Row({ space: 2 }) {
                  Text(`${this.currentPage}`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.font_primary'))
                  Text($r('app.string.board_page_sep'))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_tertiary'))
                  Text(`${this.totalPages}`)
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .padding({ left: 10, right: 10 })

                Button($r('app.string.board_next_page'), { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(13)
                  .backgroundColor(this.hasMore
                    ? $r('sys.color.comp_background_list_card')
                    : $r('sys.color.comp_background_tertiary'))
                  .fontColor(this.hasMore ? $r('sys.color.brand') : $r('sys.color.font_tertiary'))
                  .onClick(() => {
                    if (this.hasMore) {
                      this.goToPaged(this.currentPage + 1);
                    }
                  })
              }
              .width('100%')
              .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
              .alignItems(VerticalAlign.Center)
            }
          }
          ListItem() {
            Column()
              .width('100%')
              .height(96)
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .alignListItem(ListItemAlign.Center)
      .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        top: DesignTokens.SPACE_SM,
        bottom: 0
      })
      .onReachEnd(() => {
        this.loadNextPageAuto();
      })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_secondary'))

      if (this.boardInfo === null || this.boardInfo.readOnly !== true) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(24)
            .fontColor([$r('sys.color.font_on_primary')])
        }
        .width(56)
        .height(56)
        .backgroundColor($r('sys.color.brand'))
        .shadow({ radius: 12, color: '#33000000', offsetX: 0, offsetY: 4 })
        .margin({ right: 20, bottom: 24 })
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.board_compose_new'))
        .onClick(() => {
          this.onOpenCompose({
            mode: 'new_topic',
            boardSlug: this.boardParam.slug,
            boardName: this.displayBoardName(),
            boardAnonymous: this.boardInfo !== null && this.boardInfo.anonymous === true,
            topicId: '',
            threadDetailPath: '',
            originalTitle: '',
            parentPostId: '',
            parentFloorNumber: -1,
            parentAuthor: '',
            parentSnippet: ''
          });
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
