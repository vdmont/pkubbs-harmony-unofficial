import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_DISCLAIMER_VERSION,
  APP_STORAGE_FONT_SCALE,
  AuthState,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  CURRENT_DISCLAIMER_VERSION,
  FontScaleLevel,
  SafeLogger,
  ThreadSummary
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import {
  BoardRouteParam,
  ROUTE_BOARD_THREADS,
  ROUTE_DIAGNOSTICS,
  ROUTE_SEARCH,
  ROUTE_THREAD_DETAIL,
  ROUTE_WEB_FALLBACK,
  ThreadRouteParam,
  WebFallbackParam
} from '../model/NavRouteParams';
import { BoardsView } from '../views/BoardsView';
import { BoardThreadsPage } from '../views/BoardThreadsPage';
import { DisclaimerView } from '../views/DisclaimerView';
import { FavoritesView } from '../views/FavoritesView';
import { LoginWebViewView } from '../views/LoginWebViewView';
import { SearchPage } from '../views/SearchPage';
import { SettingsView } from '../views/SettingsView';
import { SpikeDiagnosticsView } from '../views/SpikeDiagnosticsView';
import { ThreadDetailPageView } from '../views/ThreadDetailPage';
import { TopTenView } from '../views/TopTenView';
import { WebFallbackPage } from '../views/WebFallbackPage';

@Entry
@Component
struct Index {
  @StorageProp(APP_STORAGE_DISCLAIMER_VERSION) disclaimerVersion: number = 0;
  @StorageProp(APP_STORAGE_AUTH_STATE) authState: AuthState = AuthState.UNAUTHENTICATED;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @State showLoginWebView: boolean = false;
  @State enteredShellManually: boolean = false;
  @State activeTabIndex: number = 0;
  @State isOffline: boolean = false;
  private navPathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.checkConnectivity();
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

  private openBoard(board: BoardInfo): void {
    const param: BoardRouteParam = {
      slug: board.slug.length > 0 ? board.slug : board.id,
      name: board.name.length > 0 ? board.name : board.slug,
      description: board.description
    };
    this.navPathStack.pushPathByName(ROUTE_BOARD_THREADS, param);
  }

  private openThread(thread: ThreadSummary): void {
    const param: ThreadRouteParam = {
      detailPath: thread.detailPath,
      title: thread.title,
      boardSlug: thread.boardId,
      boardName: thread.boardName,
      author: thread.author,
      replyCount: thread.replyCount
    };
    this.navPathStack.pushPathByName(ROUTE_THREAD_DETAIL, param);
  }

  @Builder
  private TabItemBuilder(index: number, label: Resource, icon: Resource, activeIcon: Resource) {
    Column({ space: 3 }) {
      SymbolGlyph(this.activeTabIndex === index ? activeIcon : icon)
        .fontSize(22)
        .fontColor([this.activeTabIndex === index ? $r('sys.color.icon_emphasize') : $r('sys.color.icon_secondary')])
      Text(label)
        .fontSize(10)
        .fontWeight(this.activeTabIndex === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTabIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .border({ width: { top: 0.5 }, color: $r('sys.color.comp_divider') })
    .accessibilityText(label)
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
            this.navPathStack.pop();
          },
          onOpenThread: (thread: ThreadSummary) => {
            this.openThread(thread);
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
            this.navPathStack.pop();
          },
          onOpenBoard: (board: BoardInfo) => {
            this.openBoard(board);
          },
          onOpenWebFallback: (path: string, title: string) => {
            const wp: WebFallbackParam = { path: path, title: title };
            this.navPathStack.pushPathByName(ROUTE_WEB_FALLBACK, wp);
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
            this.navPathStack.pop();
          },
          onOpenBoard: (board: BoardInfo) => {
            this.openBoard(board);
          },
          onOpenThread: (thread: ThreadSummary) => {
            this.openThread(thread);
          }
        })
      }
      .hideTitleBar(true)
    } else if (name === ROUTE_WEB_FALLBACK) {
      NavDestination() {
        WebFallbackPage({
          webParam: param as WebFallbackParam,
          onBack: () => {
            this.navPathStack.pop();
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
            .accessibilityText($r('app.string.action_back'))
            .onClick(() => {
              this.navPathStack.pop();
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
                  this.navPathStack.clear();
                  this.enteredShellManually = false;
                  this.showLoginWebView = true;
                }
              })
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

        Tabs({ barPosition: BarPosition.End, index: this.activeTabIndex }) {
          TabContent() {
            TopTenView({
              onOpenThread: (thread: ThreadSummary) => {
                this.openThread(thread);
              },
              onOpenBoard: (board: BoardInfo) => {
                this.openBoard(board);
              },
              onOpenSearch: () => {
                this.navPathStack.pushPathByName(ROUTE_SEARCH, new Object());
              },
              onRequireLogin: () => {
                this.showLoginWebView = true;
              }
            })
          }
          .tabBar(this.TabItemBuilder(0, $r('app.string.tab_topten'), $r('sys.symbol.flame'), $r('sys.symbol.flame_fill')))

          TabContent() {
            BoardsView({
              onOpenBoard: (board: BoardInfo) => {
                this.openBoard(board);
              },
              onRequireLogin: () => {
                this.showLoginWebView = true;
              }
            })
          }
          .tabBar(this.TabItemBuilder(1, $r('app.string.tab_boards'), $r('sys.symbol.square_grid_2x2'), $r('sys.symbol.square_grid_2x2')))

          TabContent() {
            FavoritesView({
              onOpenThread: (thread: ThreadSummary) => {
                this.openThread(thread);
              },
              onOpenBoard: (board: BoardInfo) => {
                this.openBoard(board);
              }
            })
          }
          .tabBar(this.TabItemBuilder(2, $r('app.string.tab_favorites'), $r('sys.symbol.star'), $r('sys.symbol.star_fill')))

          TabContent() {
            SettingsView({
              onOpenLogin: () => {
                this.showLoginWebView = true;
              },
              onOpenDiagnostics: () => {
                this.navPathStack.pushPathByName(ROUTE_DIAGNOSTICS, new Object());
              }
            })
          }
          .tabBar(this.TabItemBuilder(3, $r('app.string.tab_settings'), $r('sys.symbol.gearshape'), $r('sys.symbol.gearshape_fill')))
        }
        .layoutWeight(1)
        .barHeight(56)
        .barBackgroundColor($r('sys.color.comp_background_list_card'))
        .onChange((index: number) => {
          this.activeTabIndex = index;
          this.checkConnectivity();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_secondary'))
    }
    .navDestination(this.PageMap)
    .mode(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? NavigationMode.Split : NavigationMode.Stack)
    .hideTitleBar(true)
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      if (this.disclaimerVersion < CURRENT_DISCLAIMER_VERSION) {
        DisclaimerView({
          onAccepted: () => {
            if (this.authState !== AuthState.AUTHENTICATED) {
              this.showLoginWebView = true;
            }
          }
        })
      } else if (this.showLoginWebView || (this.authState !== AuthState.AUTHENTICATED && !this.enteredShellManually)) {
        LoginWebViewView({
          onEnterShell: () => {
            this.enteredShellManually = true;
            this.showLoginWebView = false;
            this.checkConnectivity();
          }
        })
      } else {
        this.MainShell()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
