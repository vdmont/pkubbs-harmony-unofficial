import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  BoardDirectoryData,
  BoardInfo,
  BoardZone,
  FontScaleLevel,
  SafeLogger
} from '@pkubbs/common_core';
import { DesignTokens } from '@pkubbs/common_ui';
import { CachedDataResult } from '@pkubbs/bbs_datasource';
import { AppServices } from '../services/AppServices';

@Component
export struct BoardsView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @State zones: BoardZone[] = [];
  @State boards: BoardInfo[] = [];
  @State selectedSection: string = '';
  @State filterText: string = '';
  @State isLoading: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.loadDirectory('', false);
  }

  private async loadDirectory(sectionParam: string, forceRefresh: boolean): Promise<void> {
    if (this.isLoading) {
      return;
    }
    this.errorMessage = '';
    this.sessionExpired = false;
    this.selectedSection = sectionParam;
    if (!forceRefresh) {
      const cached: CachedDataResult<BoardDirectoryData> | null =
        await AppServices.bbsRepository.getCachedBoardDirectory(sectionParam);
      if (cached !== null) {
        if (sectionParam.length === 0 && cached.data.zones.length > 0) {
          this.zones = cached.data.zones;
        } else if (this.zones.length === 0 && cached.data.zones.length > 0) {
          this.zones = cached.data.zones;
        }
        this.boards = cached.data.boards;
        if (cached.isFresh) {
          return;
        }
      }
    }
    this.isLoading = true;
    try {
      const data: BoardDirectoryData = await AppServices.bbsRepository.getBoardDirectory(sectionParam, forceRefresh);
      if (sectionParam.length === 0 && data.zones.length > 0) {
        this.zones = data.zones;
      } else if (this.zones.length === 0 && data.zones.length > 0) {
        this.zones = data.zones;
      }
      this.boards = data.boards;
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`BoardsView load failed: ${String(err)}`);
        this.errorMessage = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoading = false;
    }
  }

  private filteredBoards(): BoardInfo[] {
    const q: string = this.filterText.trim().toLowerCase();
    if (q.length === 0) {
      return this.boards;
    }
    const out: BoardInfo[] = [];
    for (let i = 0; i < this.boards.length; i++) {
      const b: BoardInfo = this.boards[i];
      if (b.name.toLowerCase().includes(q) || b.slug.toLowerCase().includes(q) ||
        b.zoneName.toLowerCase().includes(q)) {
        out.push(b);
      }
    }
    return out;
  }

  @Builder
  private ZonePill(label: ResourceStr | string, sectionParam: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.selectedSection === sectionParam ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.selectedSection === sectionParam ? $r('sys.color.font_on_primary') : $r('sys.color.font_secondary'))
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(this.selectedSection === sectionParam
        ? $r('sys.color.brand')
        : $r('sys.color.comp_background_list_card'))
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .margin({ right: 8 })
      .onClick(() => {
        this.loadDirectory(sectionParam, false);
      })
  }

  @Builder
  private BoardRow(board: BoardInfo, showDivider: boolean) {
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

      if (showDivider) {
        Divider()
          .color($r('sys.color.comp_divider'))
          .strokeWidth(0.5)
          .margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
      }
    }
    .width('100%')
  }

  build() {
    Scroll() {
      Column({ space: DesignTokens.CARD_GAP }) {
        Row({ space: DesignTokens.SPACE_SM }) {
          Text($r('app.string.tab_boards'))
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)

          Button({ type: ButtonType.Capsule }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .accessibilityText($r('app.string.action_refresh'))
          .onClick(() => {
            this.loadDirectory(this.selectedSection, true);
          })
        }
        .width('100%')
        .padding({ left: 4, top: DesignTokens.SPACE_SM, bottom: 2 })

        // Local instant filter input (zero extra network calls)
        Row({ space: DesignTokens.SPACE_SM }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(16)
            .fontColor([$r('sys.color.icon_secondary')])
          TextInput({ text: this.filterText, placeholder: $r('app.string.boards_search_placeholder') })
            .layoutWeight(1)
            .height(38)
            .fontSize(DesignTokens.scaledFont(14, this.fontScale))
            .backgroundColor(Color.Transparent)
            .onChange((val: string) => {
              this.filterText = val;
            })
        }
        .width('100%')
        .height(44)
        .padding({ left: 14, right: 14 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(DesignTokens.RADIUS_CAPSULE)

        // Horizontal zone selector pills
        if (this.zones.length > 0) {
          Scroll() {
            Row() {
              this.ZonePill($r('app.string.boards_all_zones'), '')
              ForEach(this.zones, (zone: BoardZone) => {
                this.ZonePill(zone.name, zone.sectionParam)
              }, (zone: BoardZone) => zone.sectionParam)
            }
            .padding({ left: 2, right: 2 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }

        if (this.errorMessage !== '') {
          Column({ space: DesignTokens.SPACE_SM }) {
            Text(this.errorMessage)
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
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
                  this.loadDirectory(this.selectedSection, true);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }

        if (this.isLoading) {
          Text($r('app.string.status_loading'))
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding(DesignTokens.SPACE_MD)
        } else if (this.selectedSection.length === 0 && this.filterText.trim().length === 0 && this.zones.length > 0) {
          // Overview cards: one grouped card per zone with featured board chips
          ForEach(this.zones, (zone: BoardZone) => {
            Column({ space: DesignTokens.SPACE_SM }) {
              Row({ space: DesignTokens.SPACE_SM }) {
                Text(zone.name)
                  .fontSize(DesignTokens.scaledFont(16, this.fontScale))
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('sys.color.font_primary'))
                  .layoutWeight(1)
                Text($r('app.string.boards_view_zone_hint'))
                  .fontSize(12)
                  .fontColor($r('sys.color.brand'))
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(14)
                  .fontColor([$r('sys.color.brand')])
              }
              .width('100%')
              .onClick(() => {
                this.loadDirectory(zone.sectionParam, false);
              })

              if (zone.featuredBoards.length > 0) {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(zone.featuredBoards, (b: BoardInfo) => {
                    Text(b.name.length > 0 ? b.name : b.slug)
                      .fontSize(DesignTokens.scaledFont(13, this.fontScale))
                      .fontColor($r('sys.color.font_primary'))
                      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                      .margin({ right: 8, bottom: 8 })
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .borderRadius(DesignTokens.RADIUS_CAPSULE)
                      .onClick(() => {
                        this.onOpenBoard(b);
                      })
                  }, (b: BoardInfo) => `${zone.sectionParam}_${b.slug}`)
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
          }, (zone: BoardZone) => zone.sectionParam)
        } else {
          // Flat searchable list of boards (either filtered or inside selected zone)
          Column() {
            if (this.filteredBoards().length === 0) {
              Text($r('app.string.boards_empty'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.filteredBoards(), (board: BoardInfo, index: number) => {
                this.BoardRow(board, index < this.filteredBoards().length - 1)
              }, (board: BoardInfo) => board.slug)
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(DesignTokens.RADIUS_CARD)
        }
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
