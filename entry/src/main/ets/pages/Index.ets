import { ComponentContent } from '@kit.ArkUI';
import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_APP_LANGUAGE,
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOOTSTRAP_READY,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_DISCLAIMER_VERSION,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_NAV_DEPTH,
  APP_STORAGE_PENDING_DEEP_LINK,
  APP_STORAGE_THEME_MODE,
  APP_STORAGE_UNREAD_COUNT,
  AppLanguage,
  AuthState,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  CURRENT_DISCLAIMER_VERSION,
  DeepLinkTarget,
  FontScaleLevel,
  SafeLogger,
  ThemeMode,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens, GlassSurfaceHelper, UnofficialBanner } from '@pkubbs/common_ui';
import {
  BoardRouteParam,
  ComposeRouteParam,
  ROUTE_BOARD_THREADS,
  ROUTE_COMPOSE,
  ROUTE_DIAGNOSTICS,
  ROUTE_NOTIFICATIONS,
  ROUTE_SEARCH,
  ROUTE_THREAD_DETAIL,
  ROUTE_WEB_FALLBACK,
  ThreadRouteParam,
  WebFallbackParam
} from '../model/NavRouteParams';
import { BoardsView } from '../views/BoardsView';
import { BoardThreadsPage } from '../views/BoardThreadsPage';
import { ComposePageView } from '../views/ComposePage';
import { DisclaimerView } from '../views/DisclaimerView';
import { FavoritesView } from '../views/FavoritesView';
import { LoginWebViewView } from '../views/LoginWebViewView';
import { NotificationsPageView } from '../views/NotificationsPage';
import { SearchPage } from '../views/SearchPage';
import { SettingsView } from '../views/SettingsView';
import { SpikeDiagnosticsView } from '../views/SpikeDiagnosticsView';
import { ThreadDetailPageView } from '../views/ThreadDetailPage';
import { TopTenView } from '../views/TopTenView';
import { WebFallbackPage } from '../views/WebFallbackPage';
import { AppServices } from '../services/AppServices';

@Builder
function buildSplitPlaceholder() {
  Column({ space: DesignTokens.CARD_GAP }) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph($r('sys.symbol.flame_fill'))
        .fontSize(36)
        .fontColor([$r('sys.color.brand')])
    }
    .width(76)
    .height(76)
    .borderRadius(38)
    .backgroundColor($r('app.color.bg_surface'))
    .border({ width: 0.5, color: $r('app.color.border_subtle') })

    Text($r('app.string.split_placeholder_title'))
      .fontSize(20)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.text_primary'))

    Text($r('app.string.split_placeholder_desc'))
      .fontSize(13)
      .fontColor($r('app.color.text_secondary'))
      .textAlign(TextAlign.Center)
      .constraintSize({ maxWidth: 340 })

    Text($r('app.string.split_placeholder_shortcuts'))
      .fontSize(11)
      .fontColor($r('app.color.text_secondary'))
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_subtle') })
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .margin({ top: 4 })

    Text($r('app.string.unofficial_banner_short'))
      .fontSize(11)
      .fontColor($r('app.color.text_secondary'))
      .margin({ top: 12 })
  }
  .width('100%')
  .height('100%')
  .justifyContent(FlexAlign.Center)
  .alignItems(HorizontalAlign.Center)
  .padding(DesignTokens.SPACE_LG)
  .backgroundColor(Color.Transparent)
}

@Entry
@Component
struct Index {
  @StorageProp(APP_STORAGE_BOOTSTRAP_READY) @Watch('onBootstrapOrThemeChange') bootstrapReady: boolean = false;
  @StorageProp(APP_STORAGE_DISCLAIMER_VERSION) @Watch('tryConsumeDeepLink') disclaimerVersion: number = 0;
  @StorageProp(APP_STORAGE_AUTH_STATE) @Watch('tryConsumeDeepLink') authState: AuthState = AuthState.UNAUTHENTICATED;
  @StorageProp(APP_STORAGE_PENDING_DEEP_LINK) @Watch('tryConsumeDeepLink') pendingDeepLinkJson: string = '';
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_UNREAD_COUNT) unreadCount: number = 0;
  @StorageProp(APP_STORAGE_THEME_MODE) @Watch('rebuildSplitPlaceholder') themeMode: ThemeMode = ThemeMode.SYSTEM;
  @StorageProp(APP_STORAGE_APP_LANGUAGE) @Watch('rebuildSplitPlaceholder') appLanguage: AppLanguage = AppLanguage.SYSTEM;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) @Watch('rebuildSplitPlaceholder') effectiveLang: string = 'zh';
  @StorageProp('pkubbs_config_version') @Watch('rebuildSplitPlaceholder') configVersion: number = 0;
  @State showLoginWebView: boolean = false;
  @State enteredShellManually: boolean = false;
  @State activeTabIndex: number = 0;
  @State isOffline: boolean = false;
  @State splitPlaceholderVersion: number = 0;
  private navPathStack: NavPathStack = new NavPathStack();
  private splitPlaceholderContent: ComponentContent<Object> | null = null;

  aboutToAppear(): void {
    this.checkConnectivity();
    this.tryConsumeDeepLink();
    if (this.bootstrapReady) {
      this.rebuildSplitPlaceholder();
    }
  }

  private onBootstrapOrThemeChange(): void {
    this.tryConsumeDeepLink();
    if (this.bootstrapReady) {
      this.rebuildSplitPlaceholder();
    }
  }

  private rebuildSplitPlaceholder(): void {
    if (!this.bootstrapReady) {
      return;
    }
    try {
      this.splitPlaceholderContent = new ComponentContent<Object>(
        this.getUIContext(),
        wrapBuilder(buildSplitPlaceholder)
      );
      this.splitPlaceholderVersion++;
    } catch (err) {
      SafeLogger.warn(`splitPlaceholder init warning: ${String(err)}`);
      this.splitPlaceholderContent = null;
    }
  }

  private syncNavDepth(): void {
    AppStorage.setOrCreate(APP_STORAGE_NAV_DEPTH, this.navPathStack.size());
  }

  private pushRoute(name: string, param: Object): void {
    this.navPathStack.pushPathByName(name, param);
    this.syncNavDepth();
  }

  private popRoute(): void {
    this.navPathStack.pop();
    this.syncNavDepth();
  }

  private clearRoutes(): void {
    this.navPathStack.clear();
    this.syncNavDepth();
  }

  private tryConsumeDeepLink(): void {
    if (!this.bootstrapReady || this.disclaimerVersion < CURRENT_DISCLAIMER_VERSION) {
      return;
    }
    if (this.authState !== AuthState.AUTHENTICATED && !this.enteredShellManually) {
      return;
    }
    const raw: string = this.pendingDeepLinkJson;
    if (raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate(APP_STORAGE_PENDING_DEEP_LINK, '');
    try {
      const target: DeepLinkTarget = JSON.parse(raw) as DeepLinkTarget;
      if (target.kind === 'thread' && target.path.length > 0) {
        this.openThread({
          id: target.path,
          boardId: '',
          boardName: '',
          title: '',
          author: '',
          replyCount: 0,
          updatedAt: '',
          pinned: false,
          detailPath: target.path
        });
      } else if (target.kind === 'board' && target.slug.length > 0) {
        this.openBoard({
          id: target.slug,
          slug: target.slug,
          name: target.titleHint.length > 0 ? target.titleHint : target.slug,
          zoneId: '',
          zoneName: '',
          description: ''
        });
      }
    } catch (err) {
      SafeLogger.warn(`Deep link dispatch failed: ${String(err)}`);
    }
  }

  private checkConnectivity(): void {
    try {
      this.isOffline = !connection.hasDefaultNetSync();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Connectivity check warning: code=${bizErr.code}`);
      this.isOffline = false;
    }
  }

  private openBoard(board: BoardInfo, fromPrimaryPane: boolean = false): void {
    const param: BoardRouteParam = {
      slug: board.slug.length > 0 ? board.slug : board.id,
      name: board.name.length > 0 ? board.name : board.slug,
      description: board.description
    };
    if (fromPrimaryPane && BreakpointHelper.isSplitCapable(this.currentBreakpoint) && this.navPathStack.size() > 0) {
      this.navPathStack.clear();
    }
    this.pushRoute(ROUTE_BOARD_THREADS, param);
  }

  private openThread(thread: ThreadSummary, fromPrimaryPane: boolean = false): void {
    const param: ThreadRouteParam = {
      detailPath: thread.detailPath,
      title: thread.title,
      boardSlug: thread.boardId,
      boardName: thread.boardName,
      author: thread.author,
      replyCount: thread.replyCount
    };
    if (fromPrimaryPane && BreakpointHelper.isSplitCapable(this.currentBreakpoint)) {
      const names: string[] = this.navPathStack.getAllPathName();
      if (names.length > 0 && names[names.length - 1] === ROUTE_THREAD_DETAIL) {
        this.navPathStack.replacePathByName(ROUTE_THREAD_DETAIL, param);
        this.syncNavDepth();
        return;
      }
    }
    this.pushRoute(ROUTE_THREAD_DETAIL, param);
  }

  private switchTab(index: number): void {
    if (this.activeTabIndex !== index) {
      this.activeTabIndex = index;
      this.checkConnectivity();
    }
  }

  @Builder
  private FloatingTabButton(index: number, label: Resource, icon: Resource, activeIcon: Resource, shortcutKey: string) {
    Column({ space: 2 }) {
      SymbolGlyph(this.activeTabIndex === index ? activeIcon : icon)
        .fontSize(22)
        .fontColor([this.activeTabIndex === index ? $r('sys.color.brand') : $r('sys.color.icon_secondary')])
      Text(label)
        .fontSize(10)
        .fontWeight(this.activeTabIndex === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTabIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(24)
    .hoverEffect(HoverEffect.Highlight)
    .accessibilityText(label)
    .keyboardShortcut(shortcutKey, [ModifierKey.CTRL], () => {
      this.switchTab(index);
    })
    .onClick(() => {
      this.switchTab(index);
    })
  }

  @Builder
  private RailTabButton(index: number, label: Resource, icon: Resource, activeIcon: Resource, shortcutKey: string) {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.activeTabIndex === index ? activeIcon : icon)
          .fontSize(22)
          .fontColor([this.activeTabIndex === index ? $r('sys.color.brand') : $r('sys.color.icon_secondary')])
      }
      .width(44)
      .height(34)
      .borderRadius(17)
      .backgroundColor(this.activeTabIndex === index ? $r('sys.color.comp_background_tertiary') : Color.Transparent)

      Text(label)
        .fontSize(10)
        .fontWeight(this.activeTabIndex === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTabIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .borderRadius(12)
    .hoverEffect(HoverEffect.Highlight)
    .accessibilityText(label)
    .keyboardShortcut(shortcutKey, [ModifierKey.CTRL], () => {
      this.switchTab(index);
    })
    .onClick(() => {
      this.switchTab(index);
    })
  }

  @Builder
  private SideNavigationRail() {
    Column({ space: 8 }) {
      this.RailTabButton(0, $r('app.string.tab_topten'), $r('sys.symbol.flame'), $r('sys.symbol.flame_fill'), '1')
      this.RailTabButton(1, $r('app.string.tab_boards'), $r('sys.symbol.square_grid_2x2'), $r('sys.symbol.square_grid_2x2'), '2')
      this.RailTabButton(2, $r('app.string.tab_favorites'), $r('sys.symbol.star'), $r('sys.symbol.star_fill'), '3')
      this.RailTabButton(3, $r('app.string.tab_settings'), $r('sys.symbol.gearshape'), $r('sys.symbol.gearshape_fill'), '4')

      Blank()

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(19)
          .fontColor([$r('sys.color.icon_primary')])
      }
      .width(42)
      .height(42)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .hoverEffect(HoverEffect.Highlight)
      .accessibilityText($r('app.string.search_title'))
      .keyboardShortcut('f', [ModifierKey.CTRL], () => {
        this.pushRoute(ROUTE_SEARCH, new Object());
      })
      .onClick(() => {
        this.pushRoute(ROUTE_SEARCH, new Object());
      })

      Stack({ alignContent: Alignment.TopEnd }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.bell'))
            .fontSize(19)
            .fontColor([$r('sys.color.icon_primary')])
        }
        .width(42)
        .height(42)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.notif_title'))
        .onClick(() => {
          this.pushRoute(ROUTE_NOTIFICATIONS, new Object());
        })

        if (this.unreadCount > 0) {
          Column()
            .width(9)
            .height(9)
            .borderRadius(5)
            .backgroundColor($r('sys.color.alert'))
            .margin({ top: 3, right: 3 })
        }
      }
      .width(42)
      .height(42)
    }
    .width(68)
    .height('100%')
    .padding({ top: 12, bottom: 16, left: 6, right: 6 })
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: { right: 0.5 }, color: $r('sys.color.comp_divider') })
  }

  @Builder
  private FloatingBottomDock() {
    Row({ space: 2 }) {
      this.FloatingTabButton(0, $r('app.string.tab_topten'), $r('sys.symbol.flame'), $r('sys.symbol.flame_fill'), '1')
      this.FloatingTabButton(1, $r('app.string.tab_boards'), $r('sys.symbol.square_grid_2x2'), $r('sys.symbol.square_grid_2x2'), '2')
      this.FloatingTabButton(2, $r('app.string.tab_favorites'), $r('sys.symbol.star'), $r('sys.symbol.star_fill'), '3')
      this.FloatingTabButton(3, $r('app.string.tab_settings'), $r('sys.symbol.gearshape'), $r('sys.symbol.gearshape_fill'), '4')
    }
    .width('88%')
    .constraintSize({ maxWidth: 380 })
    .height(58)
    .padding({ left: 8, right: 8 })
    .margin({ bottom: 12 })
    .borderRadius(29)
    .backgroundColor($r('app.color.glass_dock_bg'))
    .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
    .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
    .shadow({ radius: 22, color: '#38000000', offsetX: 0, offsetY: 6 })
  }

  @Builder
  private PlaceholderCard(symbol: Resource, title: ResourceStr, desc: ResourceStr) {
    Row({ space: DesignTokens.CARD_GAP }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(symbol)
          .fontSize(22)
          .fontColor([$r('sys.color.brand')])
      }
      .width(42)
      .height(42)
      .borderRadius(21)
      .backgroundColor($r('sys.color.comp_background_tertiary'))

      Column({ space: 4 }) {
        Text(title)
          .fontSize(DesignTokens.scaledFont(16, this.fontScale))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')

        Text(desc)
          .fontSize(DesignTokens.scaledFont(13, this.fontScale))
          .fontColor($r('sys.color.font_secondary'))
          .lineHeight(DesignTokens.scaledFont(20, this.fontScale))
          .width('100%')
      }
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(DesignTokens.SPACE_MD)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .borderRadius(DesignTokens.RADIUS_CARD)
  }

  @Builder
  private FavoritesTab() {
    Scroll() {
      Column({ space: DesignTokens.CARD_GAP }) {
        Text($r('app.string.tab_favorites'))
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')
          .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        this.PlaceholderCard(
          $r('sys.symbol.star_fill'),
          $r('app.string.favorites_placeholder_title'),
          $r('app.string.favorites_placeholder_desc')
        )
      }
      .width('100%')
      .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, bottom: DesignTokens.SPACE_LG })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .backgroundColor($r('sys.color.background_secondary'))
  }

  @Builder
  private PageMap(name: string, param: Object) {
    if (name === ROUTE_BOARD_THREADS) {
      NavDestination() {
        BoardThreadsPage({
          boardParam: param as BoardRouteParam,
          onBack: () => {
            this.popRoute();
          },
          onOpenThread: (thread: ThreadSummary) => {
            this.openThread(thread, false);
          },
          onOpenCompose: (composeParam: ComposeRouteParam) => {
            this.pushRoute(ROUTE_COMPOSE, composeParam);
          },
          onRequireLogin: () => {
            this.showLoginWebView = true;
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_THREAD_DETAIL) {
      NavDestination() {
        ThreadDetailPageView({
          threadParam: param as ThreadRouteParam,
          onBack: () => {
            this.popRoute();
          },
          onOpenBoard: (board: BoardInfo) => {
            this.openBoard(board, false);
          },
          onOpenWebFallback: (path: string, title: string) => {
            const wp: WebFallbackParam = { path: path, title: title };
            this.pushRoute(ROUTE_WEB_FALLBACK, wp);
          },
          onOpenCompose: (composeParam: ComposeRouteParam) => {
            this.pushRoute(ROUTE_COMPOSE, composeParam);
          },
          onRequireLogin: () => {
            this.showLoginWebView = true;
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_COMPOSE) {
      NavDestination() {
        ComposePageView({
          composeParam: param as ComposeRouteParam,
          onBack: () => {
            this.popRoute();
          },
          onPublished: (location: string) => {
            const cp: ComposeRouteParam = param as ComposeRouteParam;
            AppServices.bumpFeedRefreshVersion();
            this.popRoute();
            if (cp.mode === 'new_topic' && location.startsWith('/topics/')) {
              this.openThread({
                id: location,
                boardId: cp.boardSlug,
                boardName: cp.boardName,
                title: cp.originalTitle,
                author: '',
                replyCount: 0,
                updatedAt: '',
                pinned: false,
                detailPath: location.split('#')[0]
              }, false);
            }
          },
          onRequireLogin: () => {
            this.showLoginWebView = true;
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_SEARCH) {
      NavDestination() {
        SearchPage({
          onBack: () => {
            this.popRoute();
          },
          onOpenBoard: (board: BoardInfo) => {
            this.openBoard(board, false);
          },
          onOpenThread: (thread: ThreadSummary) => {
            this.openThread(thread, false);
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_NOTIFICATIONS) {
      NavDestination() {
        NotificationsPageView({
          onBack: () => {
            this.popRoute();
          },
          onOpenThread: (thread: ThreadSummary) => {
            this.openThread(thread, false);
          },
          onOpenBoard: (board: BoardInfo) => {
            this.openBoard(board, false);
          },
          onOpenWebFallback: (path: string, title: string) => {
            const wp: WebFallbackParam = { path: path, title: title };
            this.pushRoute(ROUTE_WEB_FALLBACK, wp);
          },
          onRequireLogin: () => {
            this.showLoginWebView = true;
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_WEB_FALLBACK) {
      NavDestination() {
        WebFallbackPage({
          webParam: param as WebFallbackParam,
          onBack: () => {
            this.popRoute();
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_DIAGNOSTICS) {
      NavDestination() {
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
            .hoverEffect(HoverEffect.Highlight)
            .accessibilityText($r('app.string.action_back'))
            .keyboardShortcut(FunctionKey.ESC, [], () => {
              this.popRoute();
            })
            .onClick(() => {
              this.popRoute();
            })

            Text($r('app.string.settings_open_diagnostics'))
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
            Column() {
              SpikeDiagnosticsView({
                onLoggedOut: () => {
                  this.clearRoutes();
                  this.enteredShellManually = false;
                  this.showLoginWebView = true;
                }
              })
            }
            .width('100%')
            .constraintSize({ maxWidth: BreakpointHelper.maxReadWidthVp(this.currentBreakpoint) })
            .padding(DesignTokens.SPACE_MD)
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
      .hideTitleBar(true)
    }
  }

  @Builder
  private MainShell() {
    Navigation(this.navPathStack) {
      Column() {
        UnofficialBanner({
          message: $r('app.string.unofficial_banner_short'),
          isWarning: false,
          compact: true
        })

        if (this.isOffline) {
          UnofficialBanner({
            message: $r('app.string.offline_banner'),
            isWarning: true,
            compact: true
          })
        }

        // Single Tabs instance kept in fixed tree slot so resizing across 600vp preserves all state
        Row() {
          if (BreakpointHelper.isSplitCapable(this.currentBreakpoint)) {
            this.SideNavigationRail()
          }

          Stack({ alignContent: Alignment.Bottom }) {
            Tabs({ barPosition: BarPosition.End, index: this.activeTabIndex }) {
              TabContent() {
                TopTenView({
                  onOpenThread: (thread: ThreadSummary) => {
                    this.openThread(thread, true);
                  },
                  onOpenBoard: (board: BoardInfo) => {
                    this.openBoard(board, true);
                  },
                  onOpenSearch: () => {
                    this.pushRoute(ROUTE_SEARCH, new Object());
                  },
                  onOpenNotifications: () => {
                    this.pushRoute(ROUTE_NOTIFICATIONS, new Object());
                  },
                  onRequireLogin: () => {
                    this.showLoginWebView = true;
                  }
                })
              }

              TabContent() {
                BoardsView({
                  onOpenBoard: (board: BoardInfo) => {
                    this.openBoard(board, true);
                  },
                  onRequireLogin: () => {
                    this.showLoginWebView = true;
                  }
                })
              }

              TabContent() {
                FavoritesView({
                  onOpenThread: (thread: ThreadSummary) => {
                    this.openThread(thread, true);
                  },
                  onOpenBoard: (board: BoardInfo) => {
                    this.openBoard(board, true);
                  },
                  onRequireLogin: () => {
                    this.showLoginWebView = true;
                  }
                })
              }

              TabContent() {
                SettingsView({
                  onOpenLogin: () => {
                    this.showLoginWebView = true;
                  },
                  onOpenNotifications: () => {
                    this.pushRoute(ROUTE_NOTIFICATIONS, new Object());
                  },
                  onOpenDiagnostics: () => {
                    this.pushRoute(ROUTE_DIAGNOSTICS, new Object());
                  }
                })
              }
            }
            .width('100%')
            .height('100%')
            .barHeight(0)
            .scrollable(false)
            .onChange((index: number) => {
              this.switchTab(index);
            })

            if (!BreakpointHelper.isSplitCapable(this.currentBreakpoint)) {
              this.FloatingBottomDock()
            }
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_secondary'))
    }
    .navDestination(this.PageMap)
    .mode(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? NavigationMode.Split : NavigationMode.Stack)
    .navBarWidth(BreakpointHelper.navBarWidthVp(this.currentBreakpoint))
    .navBarWidthRange([300, 520])
    .minContentWidth(360)
    .enableDragBar(true)
    .enableModeChangeAnimation(true)
    .splitPlaceholder(this.splitPlaceholderVersion >= 0 ? (this.splitPlaceholderContent ?? undefined) : undefined)
    .onNavBarStateChange(() => {
      this.syncNavDepth();
    })
    .hideTitleBar(true)
    .backgroundColor($r('sys.color.background_secondary'))
    .width('100%')
    .height('100%')
  }

  @Builder
  private LaunchSplash() {
    Column() {
      Blank()
      Column({ space: DesignTokens.CARD_GAP }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.flame_fill'))
            .fontSize(40)
            .fontColor([$r('sys.color.brand')])
        }
        .width(84)
        .height(84)
        .borderRadius(42)
        .backgroundColor($r('sys.color.comp_background_list_card'))

        Text($r('app.string.app_name'))
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))

        Text($r('app.string.splash_checking_session'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Center)
      Blank()
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('sys.color.background_secondary'))
  }

  build() {
    Stack() {
      if (!this.bootstrapReady) {
        this.LaunchSplash()
      } else if (this.disclaimerVersion < CURRENT_DISCLAIMER_VERSION) {
        DisclaimerView({
          onAccepted: () => {
            if (this.authState !== AuthState.AUTHENTICATED) {
              this.showLoginWebView = true;
            }
          }
        })
      } else if (this.authState === AuthState.AUTHENTICATED || this.enteredShellManually) {
        this.MainShell()
      } else {
        LoginWebViewView({
          isReAuthModal: false,
          onEnterShell: () => {
            this.enteredShellManually = true;
            this.showLoginWebView = false;
            this.checkConnectivity();
            this.tryConsumeDeepLink();
          }
        })
      }

      // In-context re-auth overlay: preserves NavPathStack and current reading state
      if (this.bootstrapReady && this.disclaimerVersion >= CURRENT_DISCLAIMER_VERSION &&
        this.showLoginWebView && (this.authState === AuthState.AUTHENTICATED || this.enteredShellManually)) {
        LoginWebViewView({
          isReAuthModal: true,
          onCancelReAuth: () => {
            this.showLoginWebView = false;
          },
          onEnterShell: () => {
            this.enteredShellManually = true;
            this.showLoginWebView = false;
            this.checkConnectivity();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
