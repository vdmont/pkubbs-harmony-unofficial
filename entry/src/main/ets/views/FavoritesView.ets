import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FAVORITES_VERSION,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_HISTORY_VERSION,
  APP_STORAGE_OFFLINE_VERSION,
  AppError,
  AppErrorCode,
  AuthState,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  FavoriteBoardRecord,
  FavoriteThreadRecord,
  FontScaleLevel,
  OfflineThreadRecord,
  ReadingHistoryRecord,
  SafeLogger,
  ServerFavoriteBoard,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens } from '@pkubbs/common_ui';
import { CachedDataResult } from '@pkubbs/bbs_datasource';
import { AppServices } from '../services/AppServices';

@Component
export struct FavoritesView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_FAVORITES_VERSION) @Watch('reloadFavorites') favVersion: number = 0;
  @StorageProp(APP_STORAGE_OFFLINE_VERSION) @Watch('reloadOffline') offlineVersion: number = 0;
  @StorageProp(APP_STORAGE_HISTORY_VERSION) @Watch('reloadHistory') historyVersion: number = 0;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
  @State activeSegment: number = 0;
  @State localSubTab: number = 0;
  @State serverBoards: ServerFavoriteBoard[] = [];
  @State threads: FavoriteThreadRecord[] = [];
  @State boards: FavoriteBoardRecord[] = [];
  @State offlineThreads: OfflineThreadRecord[] = [];
  @State historyItems: ReadingHistoryRecord[] = [];
  @State isLoadingServer: boolean = false;
  @State serverError: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  @State importFeedback: ResourceStr | string = '';
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.reloadFavorites();
    this.reloadOffline();
    this.reloadHistory();
    this.loadServerFavorites(false);
  }

  private async reloadFavorites(): Promise<void> {
    this.threads = await AppServices.favoritesStore.listThreads();
    this.boards = await AppServices.favoritesStore.listBoards();
  }

  private async reloadOffline(): Promise<void> {
    this.offlineThreads = await AppServices.offlineThreadsStore.listThreads();
  }

  private async reloadHistory(): Promise<void> {
    this.historyItems = await AppServices.readingHistoryStore.listRecent(200);
  }

  private async removeOfflineThread(record: OfflineThreadRecord): Promise<void> {
    const full: OfflineThreadRecord | null = await AppServices.offlineThreadsStore.getThread(record.detailPath);
    if (full !== null && full.payloadJson.length > 0) {
      try {
        const parsed = JSON.parse(full.payloadJson) as Record<string, Object>;
        const postsRaw: Object[] | undefined = parsed['posts'] as Object[] | undefined;
        if (postsRaw !== undefined && Array.isArray(postsRaw)) {
          const urls: string[] = [];
          for (let i = 0; i < postsRaw.length; i++) {
            const p: Record<string, Object> = postsRaw[i] as Record<string, Object>;
            const imgArr: string[] | undefined = p['imageUrls'] as string[] | undefined;
            if (imgArr !== undefined && Array.isArray(imgArr)) {
              for (let j = 0; j < imgArr.length; j++) {
                urls.push(imgArr[j]);
              }
            }
          }
          await AppServices.offlineMediaStore.removeImages(urls);
        }
      } catch (_err) {
        // Proceed with row deletion even if JSON parse fails
      }
    }
    await AppServices.offlineThreadsStore.removeThread(record.detailPath);
    AppServices.bumpOfflineVersion();
  }

  private async clearHistory(): Promise<void> {
    await AppServices.readingHistoryStore.clearAll();
    AppServices.bumpHistoryVersion();
  }

  private formatBytesKb(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }

  private async loadServerFavorites(forceRefresh: boolean): Promise<void> {
    if (this.isLoadingServer) {
      return;
    }
    this.serverError = '';
    this.sessionExpired = false;
    this.importFeedback = '';
    if (!forceRefresh) {
      const cached: CachedDataResult<ServerFavoriteBoard[]> | null =
        await AppServices.bbsRepository.getCachedServerFavorites();
      if (cached !== null && cached.data.length > 0) {
        this.serverBoards = cached.data;
        if (cached.isFresh) {
          return;
        }
      }
    }
    this.isLoadingServer = true;
    try {
      this.serverBoards = await AppServices.bbsRepository.getServerFavorites(forceRefresh);
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.serverError = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.serverError = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`FavoritesView server sync failed: ${String(err)}`);
        this.serverError = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoadingServer = false;
    }
  }

  private async importServerBoardsToLocal(): Promise<void> {
    if (this.serverBoards.length === 0) {
      return;
    }
    for (let i = 0; i < this.serverBoards.length; i++) {
      const sb: ServerFavoriteBoard = this.serverBoards[i];
      const already: boolean = await AppServices.favoritesStore.isBoardFavorited(sb.slug);
      if (!already) {
        await AppServices.favoritesStore.toggleBoard({
          slug: sb.slug,
          name: sb.name.length > 0 ? sb.name : sb.slug,
          zoneName: '',
          savedAt: Date.now()
        });
      }
    }
    AppServices.bumpFavoritesVersion();
    this.importFeedback = $r('app.string.fav_server_imported_toast');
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
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .fontWeight(this.activeSegment === index ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.activeSegment === index ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.activeSegment === index ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.activeSegment = index;
      })
  }

  build() {
    Column() {
      Column({ space: DesignTokens.CARD_GAP }) {
        Row({ space: DesignTokens.SPACE_SM }) {
          Text($r('app.string.tab_favorites'))
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)

          if (this.activeSegment === 0) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(16)
                .fontColor([$r('sys.color.brand')])
            }
            .width(36)
            .height(36)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .accessibilityText($r('app.string.action_refresh'))
            .onClick(() => {
              this.loadServerFavorites(true);
            })
          } else if (this.activeSegment === 3 && this.historyItems.length > 0) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.trash'))
                .fontSize(16)
                .fontColor([$r('sys.color.alert')])
            }
            .width(36)
            .height(36)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .accessibilityText($r('app.string.history_clear_btn'))
            .onClick(() => {
              this.clearHistory();
            })
          }
        }
        .width('100%')
        .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        Row({ space: 4 }) {
          this.SegmentPill($r('app.string.fav_tab_server'), 0)
          this.SegmentPill($r('app.string.fav_tab_local'), 1)
          this.SegmentPill($r('app.string.fav_tab_offline'), 2)
          this.SegmentPill($r('app.string.fav_tab_history'), 3)
        }
        .width('100%')
        .padding(4)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(DesignTokens.RADIUS_CAPSULE)
      }
      .width('100%')
      .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, bottom: DesignTokens.SPACE_SM })

      Scroll() {
        Column({ space: DesignTokens.CARD_GAP }) {
          if (this.activeSegment === 0) {
            if (this.serverError !== '') {
              Column({ space: DesignTokens.SPACE_SM }) {
                Text(this.serverError)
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
                      this.loadServerFavorites(true);
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }

            if (this.serverBoards.length > 0) {
              Row({ space: DesignTokens.SPACE_SM }) {
                Text($r('app.string.fav_server_note'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
                  .layoutWeight(1)
                Button($r('app.string.fav_server_import_btn'), { type: ButtonType.Capsule })
                  .height(30)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .backgroundColor($r('sys.color.comp_background_list_card'))
                  .fontColor($r('sys.color.brand'))
                  .onClick(() => {
                    this.importServerBoardsToLocal();
                  })
              }
              .width('100%')
              .padding({ left: 4, right: 4 })
            }

            if (this.importFeedback !== '') {
              Text(this.importFeedback)
                .fontSize(12)
                .fontColor($r('sys.color.brand'))
                .padding({ left: 8 })
                .width('100%')
            }

            Column() {
              if (this.serverBoards.length === 0) {
                Text(this.isLoadingServer ? $r('app.string.status_loading') : $r('app.string.fav_server_empty'))
                  .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                  .fontColor($r('sys.color.font_secondary'))
                  .lineHeight(20)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding(DesignTokens.SPACE_LG)
              } else {
                ForEach(this.serverBoards, (sb: ServerFavoriteBoard, index: number) => {
                  Column() {
                    Column({ space: 6 }) {
                      Row({ space: DesignTokens.SPACE_SM }) {
                        if (sb.unread) {
                          Column()
                            .width(8)
                            .height(8)
                            .borderRadius(4)
                            .backgroundColor($r('sys.color.alert'))
                        }
                        Text(AppServices.boardLocaleService.localizeBoard(sb.slug, sb.name, this.effectiveLang))
                          .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('sys.color.font_primary'))
                          .maxLines(1)
                        if (!AppServices.boardLocaleService.localizeBoard(sb.slug, sb.name, this.effectiveLang).trim().toLowerCase().includes(sb.slug.trim().toLowerCase())) {
                          Text(sb.slug)
                            .fontSize(11)
                            .fontColor($r('sys.color.font_tertiary'))
                            .maxLines(1)
                        }
                        Blank()
                        if (sb.readOnly) {
                          Text($r('app.string.fav_server_readonly_badge'))
                            .fontSize(10)
                            .fontColor($r('sys.color.font_tertiary'))
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .backgroundColor($r('sys.color.comp_background_tertiary'))
                            .borderRadius(4)
                        }
                        if (sb.todayCount > 0) {
                          Row({ space: 0 }) {
                            Text($r('app.string.fav_server_today_prefix'))
                              .fontSize(11)
                              .fontColor($r('sys.color.brand'))
                            Text(`${sb.todayCount}`)
                              .fontSize(11)
                              .fontWeight(FontWeight.Medium)
                              .fontColor($r('sys.color.brand'))
                          }
                        }
                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(15)
                          .fontColor([$r('sys.color.icon_secondary')])
                      }
                      .width('100%')
                      .onClick(() => {
                        this.onOpenBoard({
                          id: sb.slug,
                          slug: sb.slug,
                          name: sb.name.length > 0 ? sb.name : sb.slug,
                          zoneId: '',
                          zoneName: '',
                          description: sb.description
                        });
                      })

                      if (sb.lastPostTitle.length > 0 && sb.lastPostPath.length > 0) {
                        Row({ space: 6 }) {
                          Text(sb.lastPostTitle)
                            .fontSize(12)
                            .fontColor($r('sys.color.font_secondary'))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)
                          if (sb.lastPostAt.length > 0) {
                            Text(sb.lastPostAt)
                              .fontSize(10)
                              .fontColor($r('sys.color.font_tertiary'))
                          }
                        }
                        .width('100%')
                        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .borderRadius(8)
                        .onClick(() => {
                          this.onOpenThread({
                            id: sb.lastPostPath,
                            boardId: sb.slug,
                            boardName: sb.name,
                            title: sb.lastPostTitle,
                            author: sb.lastPostAuthor,
                            replyCount: 0,
                            updatedAt: sb.lastPostAt,
                            pinned: false,
                            detailPath: sb.lastPostPath
                          });
                        })
                      }
                    }
                    .width('100%')
                    .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 12, bottom: 12 })

                    if (index < this.serverBoards.length - 1) {
                      Divider()
                        .color($r('sys.color.comp_divider'))
                        .strokeWidth(0.5)
                        .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                    }
                  }
                  .width('100%')
                }, (sb: ServerFavoriteBoard) => `${sb.slug}_${this.effectiveLang}_${this.boardLocaleVersion}`)
              }
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          } else if (this.activeSegment === 1) {
            Row({ space: DesignTokens.SPACE_SM }) {
              Text($r('app.string.fav_tab_local_threads'))
                .fontSize(12)
                .fontWeight(this.localSubTab === 0 ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.localSubTab === 0 ? $r('sys.color.font_on_primary') : $r('sys.color.font_secondary'))
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.localSubTab === 0 ? $r('sys.color.brand') : $r('sys.color.comp_background_list_card'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)
                .onClick(() => {
                  this.localSubTab = 0;
                })
              Text($r('app.string.fav_tab_local_boards'))
                .fontSize(12)
                .fontWeight(this.localSubTab === 1 ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.localSubTab === 1 ? $r('sys.color.font_on_primary') : $r('sys.color.font_secondary'))
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.localSubTab === 1 ? $r('sys.color.brand') : $r('sys.color.comp_background_list_card'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)
                .onClick(() => {
                  this.localSubTab = 1;
                })
            }
            .width('100%')

            if (this.localSubTab === 0) {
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
                              Text(AppServices.boardLocaleService.localizeBoard(item.boardSlug, item.boardName, this.effectiveLang))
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
                  }, (item: FavoriteThreadRecord) => `${item.detailPath}_${this.effectiveLang}_${this.boardLocaleVersion}`)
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
                          Text(AppServices.boardLocaleService.localizeBoard(board.slug, board.name, this.effectiveLang))
                            .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                            .fontWeight(FontWeight.Medium)
                            .fontColor($r('sys.color.font_primary'))
                            .width('100%')
                          if (!AppServices.boardLocaleService.localizeBoard(board.slug, board.name, this.effectiveLang).trim().toLowerCase().includes(board.slug.trim().toLowerCase())) {
                            Text(board.slug)
                              .fontSize(12)
                              .fontColor($r('sys.color.font_tertiary'))
                              .width('100%')
                          }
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
                  }, (board: FavoriteBoardRecord) => `${board.slug}_${this.effectiveLang}_${this.boardLocaleVersion}`)
                }
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }
          } else if (this.activeSegment === 2) {
            Column() {
              if (this.offlineThreads.length === 0) {
                Text($r('app.string.offline_empty_list'))
                  .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                  .fontColor($r('sys.color.font_secondary'))
                  .lineHeight(20)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding(DesignTokens.SPACE_LG)
              } else {
                ForEach(this.offlineThreads, (item: OfflineThreadRecord, index: number) => {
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
                            Text(AppServices.boardLocaleService.localizeBoard(item.boardSlug, item.boardName, this.effectiveLang))
                              .fontSize(11)
                              .fontColor($r('sys.color.brand'))
                          }
                          Text(`${item.postCount}`)
                            .fontSize(11)
                            .fontColor($r('sys.color.font_tertiary'))
                          Text(this.formatBytesKb(item.bytes))
                            .fontSize(11)
                            .fontColor($r('sys.color.font_tertiary'))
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
                          replyCount: item.postCount,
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
                        this.removeOfflineThread(item);
                      })
                    }
                    .width('100%')
                    .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_SM, top: 12, bottom: 12 })

                    if (index < this.offlineThreads.length - 1) {
                      Divider()
                        .color($r('sys.color.comp_divider'))
                        .strokeWidth(0.5)
                        .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                    }
                  }
                  .width('100%')
                }, (item: OfflineThreadRecord) => `${item.detailPath}_${item.savedAt}_${this.effectiveLang}_${this.boardLocaleVersion}`)
              }
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          } else {
            Column() {
              if (this.historyItems.length === 0) {
                Text($r('app.string.history_empty_list'))
                  .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                  .fontColor($r('sys.color.font_secondary'))
                  .lineHeight(20)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding(DesignTokens.SPACE_LG)
              } else {
                ForEach(this.historyItems, (item: ReadingHistoryRecord, index: number) => {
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
                            Text(AppServices.boardLocaleService.localizeBoard(item.boardSlug, item.boardName, this.effectiveLang))
                              .fontSize(11)
                              .fontColor($r('sys.color.brand'))
                          }
                          Row({ space: 1 }) {
                            Text($r('app.string.history_floor_prefix'))
                              .fontSize(11)
                              .fontColor($r('sys.color.font_tertiary'))
                            Text(`${item.lastFloor}`)
                              .fontSize(11)
                              .fontWeight(FontWeight.Medium)
                              .fontColor($r('sys.color.font_secondary'))
                            Text($r('app.string.thread_floor_suffix'))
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
                          replyCount: item.totalFloors,
                          updatedAt: '',
                          pinned: false,
                          detailPath: item.detailPath
                        });
                      })
                    }
                    .width('100%')
                    .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 12, bottom: 12 })

                    if (index < this.historyItems.length - 1) {
                      Divider()
                        .color($r('sys.color.comp_divider'))
                        .strokeWidth(0.5)
                        .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                    }
                  }
                  .width('100%')
                }, (item: ReadingHistoryRecord) => `${item.detailPath}_${item.lastFloor}_${item.lastReadAt}_${this.effectiveLang}_${this.boardLocaleVersion}`)
              }
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }

          if (this.activeSegment === 1) {
            Text($r('app.string.fav_local_note'))
              .fontSize(12)
              .fontColor($r('sys.color.font_tertiary'))
              .width('100%')
              .padding({ left: 8, right: 8 })
          } else if (this.activeSegment === 2) {
            Text($r('app.string.offline_local_note'))
              .fontSize(12)
              .fontColor($r('sys.color.font_tertiary'))
              .width('100%')
              .padding({ left: 8, right: 8 })
          } else if (this.activeSegment === 3) {
            Text($r('app.string.history_local_note'))
              .fontSize(12)
              .fontColor($r('sys.color.font_tertiary'))
              .width('100%')
              .padding({ left: 8, right: 8 })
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
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
