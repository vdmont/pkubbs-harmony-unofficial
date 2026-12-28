import { common } from '@kit.AbilityKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_NAV_DEPTH,
  APP_STORAGE_UNREAD_COUNT,
  AppError,
  AppErrorCode,
  AuthState,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  FontScaleLevel,
  HomeFeedData,
  SafeLogger,
  ThreadSummary,
  UserProfileSummary
} from '@pkubbs/common_core';
import { DesignTokens } from '@pkubbs/common_ui';
import { CachedDataResult } from '@pkubbs/bbs_datasource';
import { AppServices } from '../services/AppServices';
import { TopTenWidgetSnapshotStore, WidgetThreadItem } from '../services/TopTenWidgetSnapshotStore';

const REFRESH_COOLDOWN_MS: number = 3000;

@Component
export struct TopTenView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_NAV_DEPTH) navDepth: number = 0;
  @StorageProp(APP_STORAGE_AUTH_STATE) authState: AuthState = AuthState.UNAUTHENTICATED;
  @StorageProp(APP_STORAGE_UNREAD_COUNT) unreadCount: number = 0;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
  @State topTen: ThreadSummary[] = [];
  @State hotBoards: BoardInfo[] = [];
  @State isLoading: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  @State cooldownTip: boolean = false;
  private lastRefreshAt: number = 0;
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onOpenSearch: () => void = () => {};
  onOpenNotifications: () => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.loadInitialWithCache();
  }

  private async loadInitialWithCache(): Promise<void> {
    const cached: CachedDataResult<HomeFeedData> | null = await AppServices.bbsRepository.getCachedHomeFeed();
    if (cached !== null) {
      this.topTen = cached.data.topTen;
      this.hotBoards = cached.data.hotBoards;
      this.syncWidgetSnapshot(cached.data.topTen);
    }
    await this.loadHomeFeed(true, false);
  }

  private syncWidgetSnapshot(list: ThreadSummary[]): void {
    if (list.length === 0) {
      return;
    }
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const items: WidgetThreadItem[] = [];
      const limit: number = Math.min(6, list.length);
      for (let i = 0; i < limit; i++) {
        const t: ThreadSummary = list[i];
        items.push({
          rank: t.rank ?? (i + 1),
          title: t.title,
          boardName: AppServices.boardLocaleService.localizeBoard(t.boardId, t.boardName, this.effectiveLang),
          detailPath: t.detailPath
        });
      }
      TopTenWidgetSnapshotStore.saveSnapshotAndNotify(ctx, items);
    } catch (err) {
      SafeLogger.warn(`Widget snapshot sync warning: ${String(err)}`);
    }
  }

  private async loadHomeFeed(isInitial: boolean, forceRefresh: boolean): Promise<void> {
    if (this.isLoading) {
      return;
    }
    const now: number = Date.now();
    if (!isInitial && now - this.lastRefreshAt < REFRESH_COOLDOWN_MS) {
      this.cooldownTip = true;
      return;
    }
    this.cooldownTip = false;
    this.isLoading = true;
    this.errorMessage = '';
    this.sessionExpired = false;
    this.lastRefreshAt = now;
    try {
      const feed: HomeFeedData = await AppServices.bbsRepository.getHomeFeed(forceRefresh);
      this.topTen = feed.topTen;
      this.hotBoards = feed.hotBoards;
      this.syncWidgetSnapshot(feed.topTen);
      // Keep unread count / profile fresh opportunistically without extra requests on startup
      if (AppServices.currentUserProfile === null) {
        const cachedProf = await AppServices.bbsRepository.getCachedUserProfile();
        if (cachedProf !== null) {
          const p: UserProfileSummary = cachedProf.data;
          AppServices.setUserProfile(p);
        }
      }
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`TopTenView load failed: ${String(err)}`);
        this.errorMessage = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoading = false;
    }
  }

  private rankBadgeBg(rank: number): ResourceColor {
    if (rank === 1) {
      return $r('sys.color.alert');
    }
    if (rank === 2) {
      return $r('sys.color.warning');
    }
    if (rank === 3) {
      return $r('sys.color.brand');
    }
    return $r('sys.color.comp_background_tertiary');
  }

  private rankBadgeText(rank: number): ResourceColor {
    if (rank <= 3) {
      return $r('sys.color.font_on_primary');
    }
    return $r('sys.color.font_secondary');
  }

  @Builder
  private ThreadRow(item: ThreadSummary, index: number) {
    Column() {
      Row({ space: DesignTokens.CARD_GAP }) {
        Stack({ alignContent: Alignment.Center }) {
          Text(`${item.rank ?? (index + 1)}`)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.rankBadgeText(item.rank ?? (index + 1)))
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor(this.rankBadgeBg(item.rank ?? (index + 1)))
        .margin({ top: 2 })

        Column({ space: 6 }) {
          Text(item.title)
            .fontSize(DesignTokens.scaledFont(15, this.fontScale))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
            .lineHeight(DesignTokens.scaledFont(22, this.fontScale))
            .width('100%')

          Row({ space: DesignTokens.SPACE_SM }) {
            if (item.boardName.length > 0 || item.boardId.length > 0) {
              Text(AppServices.boardLocaleService.localizeBoard(item.boardId, item.boardName, this.effectiveLang))
                .fontSize(11)
                .fontColor($r('sys.color.brand'))
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)
                .onClick(() => {
                  if (item.boardId.length > 0) {
                    this.onOpenBoard({
                      id: item.boardId,
                      slug: item.boardId,
                      name: item.boardName.length > 0 ? item.boardName : item.boardId,
                      zoneId: '',
                      zoneName: '',
                      description: ''
                    });
                  }
                })
            }

            if (item.replyCount > 0) {
              Row({ space: 2 }) {
                Text(`${item.replyCount}`)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
                Text($r('app.string.topten_reply_suffix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(15)
          .fontColor([$r('sys.color.icon_secondary')])
          .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        top: 12,
        bottom: 12
      })
      .onClick(() => {
        this.onOpenThread(item);
      })

      if (index < this.topTen.length - 1) {
        Divider()
          .color($r('sys.color.comp_divider'))
          .strokeWidth(0.5)
          .margin({ left: 52, right: DesignTokens.SPACE_MD })
      }
    }
    .width('100%')
  }

  build() {
    Scroll() {
      Column({ space: DesignTokens.CARD_GAP }) {
        // Header row with title + capsule refresh button
        Row({ space: DesignTokens.SPACE_SM }) {
          Text($r('app.string.tab_topten'))
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(16)
                .fontColor([$r('sys.color.icon_primary')])
              if (this.unreadCount > 0) {
                Text(this.unreadCount > 99 ? '99+' : `${this.unreadCount}`)
                  .fontSize(9)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('sys.color.font_on_primary'))
                  .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                  .backgroundColor($r('sys.color.alert'))
                  .borderRadius(8)
                  .offset({ x: 8, y: -6 })
              }
            }
          }
          .width(34)
          .height(34)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .accessibilityText($r('app.string.notif_title'))
          .onClick(() => {
            this.onOpenNotifications();
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(16)
              .fontColor([$r('sys.color.icon_primary')])
          }
          .width(34)
          .height(34)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .accessibilityText($r('app.string.search_title'))
          .onClick(() => {
            this.onOpenSearch();
          })

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([$r('sys.color.brand')])
              Text(this.isLoading ? $r('app.string.status_loading') : $r('app.string.action_refresh'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
            }
            .padding({ left: 10, right: 12 })
          }
          .height(34)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_refresh'))
          .keyboardShortcut('r', [ModifierKey.CTRL], () => {
            if (this.navDepth === 0) {
              this.loadHomeFeed(false, true);
            }
          })
          .keyboardShortcut(FunctionKey.F5, [], () => {
            if (this.navDepth === 0) {
              this.loadHomeFeed(false, true);
            }
          })
          .onClick(() => {
            this.loadHomeFeed(false, true);
          })
        }
        .width('100%')
        .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        if (this.cooldownTip) {
          Text($r('app.string.status_cooldown'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .padding({ left: 6 })
            .width('100%')
        }

        if (this.errorMessage !== '') {
          Column({ space: DesignTokens.SPACE_SM }) {
            Row({ space: DesignTokens.SPACE_SM }) {
              SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                .fontSize(18)
                .fontColor([$r('sys.color.alert')])
              Text(this.errorMessage)
                .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                .fontColor($r('sys.color.alert'))
                .layoutWeight(1)
            }
            .width('100%')

            Row({ space: DesignTokens.SPACE_SM }) {
              if (this.sessionExpired) {
                Button($r('app.string.action_relogin'), { type: ButtonType.Capsule })
                  .height(38)
                  .fontSize(13)
                  .backgroundColor($r('sys.color.brand'))
                  .fontColor($r('sys.color.font_on_primary'))
                  .onClick(() => {
                    this.onRequireLogin();
                  })
              }
              Button($r('app.string.action_retry'), { type: ButtonType.Capsule })
                .height(38)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  this.loadHomeFeed(true, true);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }

        // Top Ten section card
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.flame_fill'))
            .fontSize(15)
            .fontColor([$r('sys.color.brand')])
          Text($r('app.string.topten_section_title'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .padding({ left: 8, top: 2 })

        Column() {
          if (this.topTen.length === 0) {
            Column({ space: DesignTokens.SPACE_SM }) {
              Text(this.isLoading ? $r('app.string.status_loading') : $r('app.string.topten_empty'))
                .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                .fontColor($r('sys.color.font_secondary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding(DesignTokens.SPACE_LG)
          } else {
            ForEach(this.topTen, (item: ThreadSummary, index: number) => {
              this.ThreadRow(item, index)
            }, (item: ThreadSummary) => `${item.detailPath}_${item.rank ?? 0}_${this.effectiveLang}_${this.boardLocaleVersion}`)
          }
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CARD)

        // Hot Boards chip card
        if (this.hotBoards.length > 0) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.square_grid_2x2'))
              .fontSize(15)
              .fontColor([$r('sys.color.brand')])
            Text($r('app.string.topten_hot_boards_title'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .padding({ left: 8, top: 4 })

          Column() {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.hotBoards, (board: BoardInfo) => {
                Text(AppServices.boardLocaleService.localizeBoard(board.slug, board.name, this.effectiveLang))
                  .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                  .fontColor($r('sys.color.font_primary'))
                  .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                  .margin({ right: 8, bottom: 8 })
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .borderRadius(DesignTokens.RADIUS_CAPSULE)
                  .hoverEffect(HoverEffect.Highlight)
                  .onClick(() => {
                    this.onOpenBoard(board);
                  })
              }, (board: BoardInfo) => `${board.slug}_${this.effectiveLang}_${this.boardLocaleVersion}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding({
            left: DesignTokens.SPACE_MD,
            right: DesignTokens.SPACE_SM,
            top: DesignTokens.SPACE_MD,
            bottom: DesignTokens.SPACE_SM
          })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
      .padding({
        left: DesignTokens.SPACE_MD,
        right: DesignTokens.SPACE_MD,
        bottom: BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? 24 : 96
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
