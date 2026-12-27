import { webview } from '@kit.ArkWeb';
import {
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  BoardDirectoryData,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  FavoriteThreadRecord,
  FontScaleLevel,
  SafeLogger,
  ThreadDetailPage,
  ThreadSummary,
  sanitizeUrlForLog
} from '@pkubbs/common_core';
import { HostAllowlist, HtmlStructureInspector, PKU_BBS_HOME_URL, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { CachedPayloadRecord } from '@pkubbs/common_storage';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

interface LocalThreadSearchItem {
  detailPath: string;
  title: string;
  boardSlug: string;
  boardName: string;
  author: string;
  searchableBody: string;
}

@Component
export struct SearchPage {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
  @State activeTab: number = 0;
  @State queryText: string = '';
  @State allBoards: BoardInfo[] = [];
  @State isIndexingAll: boolean = false;
  @State localThreads: LocalThreadSearchItem[] = [];
  @State isLoadingBoards: boolean = false;
  @State blockedNotice: string = '';
  private webController: webview.WebviewController = new webview.WebviewController();
  onBack: () => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onOpenThread: (thread: ThreadSummary) => void = () => {};

  aboutToAppear(): void {
    this.loadLocalSources();
  }

  private async loadLocalSources(): Promise<void> {
    // 1. Load boards from full index cache first (fallback to directory cache / single network call)
    this.isLoadingBoards = true;
    try {
      const indexed: BoardInfo[] = await AppServices.bbsRepository.getCachedAllBoardsIndex();
      if (indexed.length > 0) {
        this.allBoards = indexed;
      } else {
        const cachedBoards = await AppServices.bbsRepository.getCachedBoardDirectory('');
        if (cachedBoards !== null && cachedBoards.data.boards.length > 0) {
          this.allBoards = cachedBoards.data.boards;
        } else {
          const fetched: BoardDirectoryData = await AppServices.bbsRepository.getBoardDirectory('', false);
          this.allBoards = fetched.boards;
        }
      }
    } catch (err) {
      SafeLogger.warn(`SearchPage boards load warning: ${String(err)}`);
    } finally {
      this.isLoadingBoards = false;
    }

    // 2. Load local favorites + cached read threads for instant offline full-text search
    const items: LocalThreadSearchItem[] = [];
    const seen: Set<string> = new Set<string>();
    const favThreads: FavoriteThreadRecord[] = await AppServices.favoritesStore.listThreads();
    for (let i = 0; i < favThreads.length; i++) {
      const f: FavoriteThreadRecord = favThreads[i];
      if (!seen.has(f.detailPath)) {
        seen.add(f.detailPath);
        items.push({
          detailPath: f.detailPath,
          title: f.title,
          boardSlug: f.boardSlug,
          boardName: f.boardName,
          author: f.author,
          searchableBody: ''
        });
      }
    }
    const cachedRecords: CachedPayloadRecord[] = await AppServices.readCacheStore.listByKind('thread', 60);
    for (let i = 0; i < cachedRecords.length; i++) {
      try {
        const page: ThreadDetailPage = JSON.parse(cachedRecords[i].payloadJson) as ThreadDetailPage;
        const path: string = page.detailPath;
        if (path.length === 0 || seen.has(path)) {
          continue;
        }
        seen.add(path);
        const firstAuthor: string = page.posts.length > 0 ? page.posts[0].author : '';
        const bodyParts: string[] = [];
        for (let j = 0; j < page.posts.length && j < 5; j++) {
          bodyParts.push(page.posts[j].bodyText);
        }
        items.push({
          detailPath: path,
          title: page.title.length > 0 ? page.title : path,
          boardSlug: page.boardSlug,
          boardName: page.boardName,
          author: firstAuthor,
          searchableBody: bodyParts.join(' ').toLowerCase()
        });
      } catch (_err) {
        // Skip malformed cache entries
      }
    }
    this.localThreads = items;
  }

  private async triggerAllBoardsIndex(): Promise<void> {
    if (this.isIndexingAll) {
      return;
    }
    this.isIndexingAll = true;
    try {
      const full: BoardInfo[] = await AppServices.bbsRepository.ensureAllBoardsIndex(
        (_loaded: number, _total: number, boards: BoardInfo[]) => {
          this.allBoards = boards;
        }
      );
      this.allBoards = full;
    } catch (err) {
      SafeLogger.warn(`SearchPage full index warning: ${String(err)}`);
    } finally {
      this.isIndexingAll = false;
    }
  }

  private matchedBoards(): BoardInfo[] {
    const q: string = this.queryText.trim().toLowerCase();
    if (q.length === 0) {
      return this.allBoards.slice(0, 20);
    }
    const out: BoardInfo[] = [];
    for (let i = 0; i < this.allBoards.length; i++) {
      const b: BoardInfo = this.allBoards[i];
      const locBoard: string = AppServices.boardLocaleService.localizeBoard(b.slug, b.name, this.effectiveLang).toLowerCase();
      const locZone: string = AppServices.boardLocaleService.localizeZone(b.zoneName, this.effectiveLang).toLowerCase();
      if (b.name.toLowerCase().includes(q) || b.slug.toLowerCase().includes(q) ||
        b.zoneName.toLowerCase().includes(q) || locBoard.includes(q) || locZone.includes(q)) {
        out.push(b);
      }
    }
    return out;
  }

  private matchedThreads(): LocalThreadSearchItem[] {
    const q: string = this.queryText.trim().toLowerCase();
    if (q.length === 0) {
      return this.localThreads.slice(0, 20);
    }
    const out: LocalThreadSearchItem[] = [];
    for (let i = 0; i < this.localThreads.length; i++) {
      const t: LocalThreadSearchItem = this.localThreads[i];
      if (t.title.toLowerCase().includes(q) || t.author.toLowerCase().includes(q) ||
        t.boardName.toLowerCase().includes(q) || t.boardSlug.toLowerCase().includes(q) ||
        t.searchableBody.includes(q)) {
        out.push(t);
      }
    }
    return out;
  }

  @Builder
  private SegmentPill(label: ResourceStr, index: number) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .fontWeight(this.activeTab === index ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.activeTab === index ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.activeTab === index ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.activeTab = index;
      })
  }

  private handleWebIntercept(reqUrl: string): boolean {
    if (!HostAllowlist.isBbsCookieHost(reqUrl)) {
      this.blockedNotice = sanitizeUrlForLog(reqUrl);
      SafeLogger.warn(`SearchPage WebView blocked external host: ${this.blockedNotice}`);
      return true;
    }
    this.blockedNotice = '';
    const rel: string = reqUrl.startsWith(PKU_BBS_ORIGIN)
      ? reqUrl.substring(PKU_BBS_ORIGIN.length)
      : reqUrl;
    const relNoQuery: string = rel.split('?')[0].split('#')[0];

    // Log redacted search endpoint template (never raw query text!)
    if (rel.toLowerCase().includes('search') || rel.toLowerCase().includes('query=')) {
      const masked: string = HtmlStructureInspector.maskRouteTemplate(reqUrl);
      if (masked.length > 0) {
        SafeLogger.info(`[M02-SEARCH] route=${masked}`);
      }
    }

    // Intercept thread/post links -> open natively in ThreadDetailPage
    if (/^\/(?:topics|posts)\/\d+$/.test(relNoQuery)) {
      this.onOpenThread({
        id: relNoQuery,
        boardId: '',
        boardName: '',
        title: relNoQuery,
        author: '',
        replyCount: 0,
        updatedAt: '',
        pinned: false,
        detailPath: relNoQuery
      });
      return true;
    }
    // Intercept board links -> open natively in BoardThreadsPage
    const boardMatch: RegExpExecArray | null = /^\/boards\/([^\/?#]+)$/.exec(relNoQuery);
    if (boardMatch !== null && boardMatch[1].toLowerCase() !== 'new') {
      const slug: string = boardMatch[1];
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
    return false;
  }

  build() {
    Column() {
      UnofficialBanner({
        message: $r('app.string.unofficial_banner_short'),
        isWarning: false,
        compact: true
      })

      // Native search top bar
      Column({ space: DesignTokens.SPACE_SM }) {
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

          Row({ space: DesignTokens.SPACE_XS }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(16)
              .fontColor([$r('sys.color.icon_secondary')])
            TextInput({ text: this.queryText, placeholder: $r('app.string.search_placeholder') })
              .layoutWeight(1)
              .height(36)
              .fontSize(DesignTokens.scaledFont(14, this.fontScale))
              .backgroundColor(Color.Transparent)
              .onChange((val: string) => {
                this.queryText = val;
                if (val.trim().length > 0 && this.activeTab === 0 &&
                  this.allBoards.length < 100 && !this.isIndexingAll) {
                  this.triggerAllBoardsIndex();
                }
              })
            if (this.queryText.length > 0) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.xmark'))
                  .fontSize(14)
                  .fontColor([$r('sys.color.icon_secondary')])
              }
              .width(28)
              .height(28)
              .backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.search_clear'))
              .onClick(() => {
                this.queryText = '';
              })
            }
          }
          .layoutWeight(1)
          .height(40)
          .padding({ left: 12, right: 8 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
        }
        .width('100%')

        Row({ space: 4 }) {
          this.SegmentPill($r('app.string.search_tab_boards'), 0)
          this.SegmentPill($r('app.string.search_tab_cached'), 1)
          this.SegmentPill($r('app.string.search_tab_web'), 2)
        }
        .width('100%')
        .padding(4)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(DesignTokens.RADIUS_CAPSULE)
      }
      .width('100%')
      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 10 })
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

      if (this.activeTab === 2) {
        // Scoped live authenticated PKU BBS web search bridge
        Column() {
          Text($r('app.string.search_web_hint'))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
            .width('100%')
            .backgroundColor($r('sys.color.background_secondary'))

          if (this.blockedNotice.length > 0) {
            Text(this.blockedNotice)
              .fontSize(11)
              .fontColor($r('sys.color.alert'))
              .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, bottom: 6 })
              .width('100%')
          }

          Web({ src: PKU_BBS_HOME_URL, controller: this.webController })
            .layoutWeight(1)
            .width('100%')
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .fileAccess(false)
            .geolocationAccess(false)
            .mixedMode(MixedMode.None)
            .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
              return this.handleWebIntercept(event.data.getRequestUrl());
            })
        }
        .layoutWeight(1)
        .width('100%')
      } else {
        Scroll() {
          Column({ space: DesignTokens.CARD_GAP }) {
            if (this.activeTab === 0) {
              Column() {
                if (this.isLoadingBoards && this.allBoards.length === 0) {
                  Text($r('app.string.status_loading'))
                    .fontSize(13)
                    .fontColor($r('sys.color.font_secondary'))
                    .padding(DesignTokens.SPACE_LG)
                    .width('100%')
                    .textAlign(TextAlign.Center)
                } else if (this.matchedBoards().length === 0) {
                  Text($r('app.string.search_no_results'))
                    .fontSize(13)
                    .fontColor($r('sys.color.font_secondary'))
                    .padding(DesignTokens.SPACE_LG)
                    .width('100%')
                    .textAlign(TextAlign.Center)
                } else {
                  ForEach(this.matchedBoards(), (board: BoardInfo, index: number) => {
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

                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(16)
                          .fontColor([$r('sys.color.icon_secondary')])
                      }
                      .width('100%')
                      .height(58)
                      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                      .onClick(() => {
                        this.onOpenBoard(board);
                      })

                      if (index < this.matchedBoards().length - 1) {
                        Divider()
                          .color($r('sys.color.comp_divider'))
                          .strokeWidth(0.5)
                          .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                      }
                    }
                    .width('100%')
                  }, (board: BoardInfo) => `${board.slug}_${this.effectiveLang}_${this.boardLocaleVersion}`)
                }
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            } else {
              Column() {
                if (this.matchedThreads().length === 0) {
                  Text(this.queryText.trim().length === 0
                    ? $r('app.string.search_empty_prompt')
                    : $r('app.string.search_no_results'))
                    .fontSize(13)
                    .fontColor($r('sys.color.font_secondary'))
                    .lineHeight(20)
                    .padding(DesignTokens.SPACE_LG)
                    .width('100%')
                    .textAlign(TextAlign.Center)
                } else {
                  ForEach(this.matchedThreads(), (item: LocalThreadSearchItem, index: number) => {
                    Column() {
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
                      .width('100%')
                      .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 12, bottom: 12 })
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

                      if (index < this.matchedThreads().length - 1) {
                        Divider()
                          .color($r('sys.color.comp_divider'))
                          .strokeWidth(0.5)
                          .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                      }
                    }
                    .width('100%')
                  }, (item: LocalThreadSearchItem) => item.detailPath)
                }
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
