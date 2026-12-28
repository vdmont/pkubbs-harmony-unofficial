import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  FontScaleLevel,
  NotificationFilterOption,
  NotificationItem,
  NotificationsPage,
  SafeLogger,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';
import { AvatarImageView } from './AvatarImageView';

@Component
export struct NotificationsPageView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @State activeFilter: string = '';
  @State filters: NotificationFilterOption[] = [];
  @State items: NotificationItem[] = [];
  @State currentPage: number = 1;
  @State totalPages: number = 1;
  @State hasMore: boolean = false;
  @State isLoading: boolean = false;
  @State isLoadingMore: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  @State openingId: string = '';
  onBack: () => void = () => {};
  onOpenThread: (thread: ThreadSummary) => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onOpenWebFallback: (path: string, title: string) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.loadPage('', 1, true, false);
  }

  private async loadPage(filter: string, page: number, replace: boolean, forceRefresh: boolean): Promise<void> {
    if (replace) {
      if (this.isLoading) {
        return;
      }
      this.isLoading = true;
      this.activeFilter = filter;
    } else {
      if (this.isLoadingMore || this.isLoading || !this.hasMore) {
        return;
      }
      this.isLoadingMore = true;
    }
    this.errorMessage = '';
    this.sessionExpired = false;
    try {
      const res: NotificationsPage = await AppServices.bbsRepository.getNotificationsPage(filter, page, forceRefresh);
      if (res.filters.length > 0) {
        this.filters = res.filters;
      }
      this.currentPage = res.currentPage;
      this.totalPages = res.totalPages;
      this.hasMore = res.hasMore;
      AppServices.setUnreadCount(res.unreadCount);
      if (replace) {
        this.items = res.items;
      } else {
        const seen: Set<string> = new Set<string>();
        const merged: NotificationItem[] = [];
        for (let i = 0; i < this.items.length; i++) {
          seen.add(this.items[i].id);
          merged.push(this.items[i]);
        }
        for (let i = 0; i < res.items.length; i++) {
          if (!seen.has(res.items[i].id)) {
            seen.add(res.items[i].id);
            merged.push(res.items[i]);
          }
        }
        this.items = merged;
      }
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`NotificationsPage load failed: ${String(err)}`);
        this.errorMessage = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoading = false;
      this.isLoadingMore = false;
    }
  }

  private normalizeNotificationPath(rawPath: string): string {
    let trimmed: string = rawPath.trim();
    if (trimmed.startsWith('https://bbs.pku.edu.cn')) {
      trimmed = trimmed.substring('https://bbs.pku.edu.cn'.length);
    } else if (trimmed.startsWith('http://bbs.pku.edu.cn')) {
      trimmed = trimmed.substring('http://bbs.pku.edu.cn'.length);
    }
    const hashIdx: number = trimmed.indexOf('#');
    if (hashIdx >= 0) {
      trimmed = trimmed.substring(0, hashIdx);
    }
    return trimmed;
  }

  private routeNativeTarget(rawTarget: string, item: NotificationItem): boolean {
    const path: string = this.normalizeNotificationPath(rawTarget);
    if (path.startsWith('/topics/') || path.startsWith('/posts/')) {
      this.onOpenThread({
        id: path,
        boardId: '',
        boardName: '',
        title: item.title.length > 0 ? item.title : item.excerpt,
        author: item.actorName,
        replyCount: 0,
        updatedAt: item.createdAt,
        pinned: false,
        detailPath: path
      });
      return true;
    }
    if (path.startsWith('/boards/')) {
      const slug: string = path.substring('/boards/'.length).split('?')[0].split('/')[0];
      if (slug.length > 0) {
        this.onOpenBoard({
          id: slug,
          slug: slug,
          name: slug,
          zoneId: '',
          zoneName: '',
          description: ''
        });
        return true;
      }
    }
    return false;
  }

  private async handleItemTap(item: NotificationItem): Promise<void> {
    if (this.openingId === item.id) {
      return;
    }
    if (this.routeNativeTarget(item.targetPath, item)) {
      if (item.unread) {
        AppServices.bbsRepository.openNotification(item.id).catch(() => {});
      }
      return;
    }
    this.openingId = item.id;
    try {
      const target: string = await AppServices.bbsRepository.openNotification(item.id);
      if (target.length > 0 && this.routeNativeTarget(target, item)) {
        return;
      }
      this.errorMessage = $r('app.string.notif_target_unavailable');
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else {
        SafeLogger.warn(`Open notification failed: ${String(err)}`);
        this.errorMessage = $r('app.string.notif_target_unavailable');
      }
    } finally {
      this.openingId = '';
    }
  }

  @Builder
  private FilterPill(label: ResourceStr | string, filterParam: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.activeFilter === filterParam ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.activeFilter === filterParam ? $r('sys.color.font_on_primary') : $r('sys.color.font_secondary'))
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(this.activeFilter === filterParam
        ? $r('sys.color.brand')
        : $r('sys.color.comp_background_list_card'))
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .margin({ right: 8 })
      .onClick(() => {
        this.loadPage(filterParam, 1, true, false);
      })
  }

  build() {
    Column() {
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
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.action_back'))
        .keyboardShortcut(FunctionKey.ESC, [], () => {
          this.onBack();
        })
        .onClick(() => {
          this.onBack();
        })

        Text($r('app.string.notif_title'))
          .fontSize(DesignTokens.scaledFont(17, this.fontScale))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)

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
          this.loadPage(this.activeFilter, 1, true, true);
        })
      }
      .width('100%')
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      // Dynamic filter pills
      Scroll() {
        Row() {
          if (this.filters.length > 0) {
            ForEach(this.filters, (f: NotificationFilterOption) => {
              this.FilterPill(f.label, f.filterParam)
            }, (f: NotificationFilterOption) => `${f.filterParam}_${f.label}`)
          } else {
            this.FilterPill($r('app.string.notif_filter_all'), '')
            this.FilterPill($r('app.string.notif_filter_unread'), 'unread')
          }
        }
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 10, bottom: 6 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .align(Alignment.Start)
      .scrollBar(BarState.Off)
      .width('100%')

      Scroll() {
        Column({ space: DesignTokens.CARD_GAP }) {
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
                    this.loadPage(this.activeFilter, 1, true, true);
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
            if (this.items.length === 0) {
              Text(this.isLoading ? $r('app.string.status_loading') : $r('app.string.notif_empty'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.items, (item: NotificationItem, index: number) => {
                Column() {
                  Row({ space: DesignTokens.SPACE_SM }) {
                    if (item.unread) {
                      Column()
                        .width(8)
                        .height(8)
                        .borderRadius(4)
                        .backgroundColor($r('sys.color.alert'))
                    }
                    AvatarImageView({ avatarUrl: item.actorAvatarUrl })

                    Column({ space: 4 }) {
                      Row({ space: DesignTokens.SPACE_SM }) {
                        if (item.actorName.length > 0) {
                          Text(item.actorName)
                            .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                            .fontWeight(FontWeight.Medium)
                            .fontColor($r('sys.color.font_primary'))
                            .maxLines(1)
                            .layoutWeight(1)
                        }
                        if (item.createdAt.length > 0) {
                          Text(item.createdAt)
                            .fontSize(11)
                            .fontColor($r('sys.color.font_tertiary'))
                        }
                      }
                      .width('100%')

                      if (item.title.length > 0) {
                        Text(item.title)
                          .fontSize(DesignTokens.scaledFont(14, this.fontScale))
                          .fontWeight(item.unread ? FontWeight.Bold : FontWeight.Medium)
                          .fontColor($r('sys.color.font_primary'))
                          .lineHeight(DesignTokens.scaledFont(20, this.fontScale))
                          .width('100%')
                      }

                      if (item.excerpt.length > 0) {
                        Text(item.excerpt)
                          .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                          .fontColor($r('sys.color.font_secondary'))
                          .lineHeight(DesignTokens.scaledFont(19, this.fontScale))
                          .maxLines(3)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .width('100%')
                      }
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    SymbolGlyph($r('sys.symbol.chevron_right'))
                      .fontSize(15)
                      .fontColor([$r('sys.color.icon_secondary')])
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                  .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 12, bottom: 12 })
                  .onClick(() => {
                    this.handleItemTap(item);
                  })

                  if (index < this.items.length - 1) {
                    Divider()
                      .color($r('sys.color.comp_divider'))
                      .strokeWidth(0.5)
                      .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                  }
                }
                .width('100%')
              }, (item: NotificationItem) => item.id)
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)

          if (this.items.length > 0) {
            if (this.hasMore) {
              Button(this.isLoadingMore ? $r('app.string.notif_loading_more') : $r('app.string.notif_load_more'),
                { type: ButtonType.Capsule })
                .width('100%')
                .height(44)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .fontColor($r('sys.color.brand'))
                .onClick(() => {
                  this.loadPage(this.activeFilter, this.currentPage + 1, false, false);
                })
            } else {
              Text($r('app.string.notif_no_more'))
                .fontSize(12)
                .fontColor($r('sys.color.font_tertiary'))
                .padding(DesignTokens.SPACE_SM)
            }
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: BreakpointHelper.maxReadWidthVp(this.currentBreakpoint) })
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 4, bottom: DesignTokens.SPACE_LG })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
