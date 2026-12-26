import { image } from '@kit.ImageKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_THREAD_LAYOUT,
  AppError,
  AppErrorCode,
  AuthState,
  BoardInfo,
  FontScaleLevel,
  PostAttachment,
  PostFloor,
  SafeLogger,
  ThreadDetailPage,
  ThreadLayoutMode
} from '@pkubbs/common_core';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { CachedDataResult, DisplayFloorItem, ThreadTreeBuilder } from '@pkubbs/bbs_datasource';
import { ThreadRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';
import { AuthenticatedImageView } from './AuthenticatedImageView';
import { AvatarImageView } from './AvatarImageView';

const REFRESH_COOLDOWN_MS: number = 3000;

@Component
export struct ThreadDetailPageView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageLink(APP_STORAGE_THREAD_LAYOUT) layoutMode: ThreadLayoutMode = ThreadLayoutMode.FLAT;
  @Prop threadParam: ThreadRouteParam = {
    detailPath: '',
    title: '',
    boardSlug: '',
    boardName: '',
    author: '',
    replyCount: 0
  };
  @State activePath: string = '';
  @State threadTitle: string = '';
  @State boardSlug: string = '';
  @State boardName: string = '';
  @State fullTopicPath: string = '';
  @State isSinglePost: boolean = false;
  @State posts: PostFloor[] = [];
  @State currentPage: number = 1;
  @State totalPages: number = 1;
  @State hasMore: boolean = false;
  @State opOnly: boolean = false;
  @State isFavorited: boolean = false;
  @State isLoading: boolean = false;
  @State isRefreshingInBackground: boolean = false;
  @State isLoadingMore: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  @State lightboxPixelMap: image.PixelMap | null = null;
  @State lightboxLabel: string = '';
  private lastRefreshAt: number = 0;
  onBack: () => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onOpenWebFallback: (path: string, title: string) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.activePath = this.threadParam.detailPath;
    this.threadTitle = this.threadParam.title;
    this.boardSlug = this.threadParam.boardSlug;
    this.boardName = this.threadParam.boardName;
    this.syncFavoriteState();
    this.loadInitialWithCache();
  }

  aboutToDisappear(): void {
    AppServices.bbsHttpClient.cancelPendingImages();
  }

  private applyDetailPage(res: ThreadDetailPage, replace: boolean): void {
    if (res.title.length > 0) {
      this.threadTitle = res.title;
    }
    if (res.boardSlug.length > 0) {
      this.boardSlug = res.boardSlug;
    }
    if (res.boardName.length > 0) {
      this.boardName = res.boardName;
    }
    this.fullTopicPath = res.fullTopicPath;
    this.isSinglePost = res.isSinglePost;
    this.currentPage = res.currentPage;
    this.totalPages = res.totalPages;
    this.hasMore = res.hasMore;

    if (replace) {
      this.posts = res.posts;
    } else {
      const seen: Set<string> = new Set<string>();
      const merged: PostFloor[] = [];
      for (let i = 0; i < this.posts.length; i++) {
        seen.add(this.posts[i].postId);
        merged.push(this.posts[i]);
      }
      for (let i = 0; i < res.posts.length; i++) {
        if (!seen.has(res.posts[i].postId)) {
          seen.add(res.posts[i].postId);
          merged.push(res.posts[i]);
        }
      }
      this.posts = merged;
    }
  }

  private async loadInitialWithCache(): Promise<void> {
    if (this.activePath.length === 0) {
      return;
    }
    const cached: CachedDataResult<ThreadDetailPage> | null =
      await AppServices.bbsRepository.getCachedThreadDetailPage(this.activePath, 1);
    if (cached !== null) {
      this.applyDetailPage(cached.data, true);
      if (cached.isFresh) {
        return;
      }
      this.isRefreshingInBackground = true;
      await this.loadPage(1, true, false);
      this.isRefreshingInBackground = false;
      return;
    }
    await this.loadPage(1, true, false);
  }

  private async syncFavoriteState(): Promise<void> {
    if (this.activePath.length === 0) {
      return;
    }
    this.isFavorited = await AppServices.favoritesStore.isThreadFavorited(this.activePath);
  }

  private async toggleFavorite(): Promise<void> {
    if (this.activePath.length === 0) {
      return;
    }
    const opAuthor: string = this.posts.length > 0 ? this.posts[0].author : this.threadParam.author;
    const saved: boolean = await AppServices.favoritesStore.toggleThread({
      detailPath: this.activePath,
      title: this.threadTitle.length > 0 ? this.threadTitle : this.activePath,
      boardSlug: this.boardSlug,
      boardName: this.boardName.length > 0 ? this.boardName : this.boardSlug,
      author: opAuthor,
      savedAt: Date.now()
    });
    this.isFavorited = saved;
    AppServices.bumpFavoritesVersion();
  }

  private async loadPage(page: number, replace: boolean, forceRefresh: boolean): Promise<void> {
    if (this.activePath.length === 0) {
      return;
    }
    if (replace) {
      if (this.isLoading) {
        return;
      }
      const now: number = Date.now();
      if (forceRefresh && this.posts.length > 0 && now - this.lastRefreshAt < REFRESH_COOLDOWN_MS) {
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
      const res: ThreadDetailPage =
        await AppServices.bbsRepository.getThreadDetailPage(this.activePath, page, forceRefresh);
      this.applyDetailPage(res, replace);
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`ThreadDetailPage load failed: ${String(err)}`);
        this.errorMessage = $r('app.string.error_load_failed');
      }
    } finally {
      this.isLoading = false;
      this.isLoadingMore = false;
    }
  }

  private openFullTopic(): void {
    if (this.fullTopicPath.length === 0) {
      return;
    }
    this.activePath = this.fullTopicPath;
    this.posts = [];
    this.isSinglePost = false;
    this.lastRefreshAt = 0;
    this.syncFavoriteState();
    this.loadInitialWithCache();
  }

  private nestedReplyCount(): number {
    const treeItems: DisplayFloorItem[] = ThreadTreeBuilder.buildDisplayList(this.posts, ThreadLayoutMode.TREE, false);
    let count: number = 0;
    for (let i = 0; i < treeItems.length; i++) {
      if (treeItems[i].depth > 0) {
        count++;
      }
    }
    return count;
  }

  private async setLayoutMode(mode: ThreadLayoutMode): Promise<void> {
    if (this.layoutMode === mode) {
      return;
    }
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.layoutMode = mode;
    });
    await AppServices.preferencesStore.setThreadLayoutMode(mode);
  }

  private displayItems(): DisplayFloorItem[] {
    return ThreadTreeBuilder.buildDisplayList(this.posts, this.layoutMode, this.opOnly);
  }

  private nonImageAttachments(floor: PostFloor): PostAttachment[] {
    const out: PostAttachment[] = [];
    for (let i = 0; i < floor.attachments.length; i++) {
      if (!floor.attachments[i].isImage) {
        out.push(floor.attachments[i]);
      }
    }
    return out;
  }

  @Builder
  private OpFilterPill(label: ResourceStr, targetOpOnly: boolean) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(13)
      .fontWeight(this.opOnly === targetOpOnly ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.opOnly === targetOpOnly ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.opOnly === targetOpOnly ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.opOnly = targetOpOnly;
      })
  }

  @Builder
  private LayoutPill(label: ResourceStr, targetMode: ThreadLayoutMode) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(13)
      .fontWeight(this.layoutMode === targetMode ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.layoutMode === targetMode ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .backgroundColor(this.layoutMode === targetMode ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .onClick(() => {
        this.setLayoutMode(targetMode);
      })
  }

  @Builder
  private FloorCard(item: DisplayFloorItem) {
    Row() {
      if (item.depth > 0) {
        Column()
          .width(item.depth * 12)
      }

      Column({ space: DesignTokens.SPACE_SM }) {
      // Floor metadata row with avatar, floor badge, author, and likes
      Row({ space: DesignTokens.SPACE_SM }) {
        AvatarImageView({ avatarUrl: item.floor.avatarUrl })

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            if (item.floor.floorNumber === 0) {
              Text($r('app.string.thread_floor_op_main'))
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_on_primary'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor($r('sys.color.brand'))
                .borderRadius(5)
            } else {
              Row({ space: 1 }) {
                Text(`${item.floor.floorNumber}`)
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_secondary'))
                Text($r('app.string.thread_floor_suffix'))
                  .fontSize(10)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(5)
            }

            if (item.floor.isOp && item.floor.floorNumber > 0) {
              Text($r('app.string.thread_op_badge'))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
                .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(4)
            }

            Text(item.floor.author.length > 0 ? item.floor.author : $r('app.string.thread_anonymous_author'))
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')

          if (item.floor.timestamp.length > 0 || item.floor.ipRegion.length > 0) {
            Row({ space: DesignTokens.SPACE_SM }) {
              if (item.floor.timestamp.length > 0) {
                Text(item.floor.timestamp)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
              if (item.floor.ipRegion.length > 0) {
                Text(item.floor.ipRegion)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
            }
            .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (item.floor.likes > 0) {
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.hand_thumbsup'))
              .fontSize(12)
              .fontColor([$r('sys.color.font_tertiary')])
            Text(`${item.floor.likes}`)
              .fontSize(11)
              .fontColor($r('sys.color.font_tertiary'))
          }
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Parent reply connection badge: shown in Flat mode only (Tree mode communicates via indentation)
      if (this.layoutMode === ThreadLayoutMode.FLAT && item.parentFloorNumber >= 0) {
        Column({ space: 2 }) {
          Row({ space: 4 }) {
            Text($r('app.string.thread_reply_to_prefix'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
            Text(`${item.parentFloorNumber}`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
            Text($r('app.string.thread_floor_suffix'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
            if (item.parentAuthor.length > 0) {
              Text(`· ${item.parentAuthor}`)
                .fontSize(11)
                .fontColor($r('sys.color.font_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width('100%')

          if (item.floor.quotedText.length === 0 && item.parentSnippet.length > 0) {
            Text(item.parentSnippet)
              .fontSize(DesignTokens.scaledFont(12, this.fontScale))
              .fontColor($r('sys.color.font_secondary'))
              .lineHeight(DesignTokens.scaledFont(17, this.fontScale))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .border({ width: { left: 3 }, color: $r('sys.color.brand') })
        .borderRadius({ topRight: 8, bottomRight: 8, topLeft: 2, bottomLeft: 2 })
      }

      // Optional quote block
      if (item.floor.quotedText.length > 0) {
        Column({ space: 2 }) {
          Text($r('app.string.thread_quote_label'))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_tertiary'))
          Text(item.floor.quotedText)
            .fontSize(DesignTokens.scaledFont(13, this.fontScale))
            .fontColor($r('sys.color.font_secondary'))
            .lineHeight(DesignTokens.scaledFont(19, this.fontScale))
            .maxLines(6)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .border({ width: { left: 3 }, color: $r('sys.color.brand') })
        .borderRadius({ topRight: 10, bottomRight: 10, topLeft: 2, bottomLeft: 2 })
      }

      // Main floor text
      if (item.floor.bodyText.length > 0) {
        Text(item.floor.bodyText)
          .fontSize(DesignTokens.scaledFont(15, this.fontScale))
          .fontColor($r('sys.color.font_primary'))
          .lineHeight(DesignTokens.scaledFont(24, this.fontScale))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
      }

      // Authenticated / external cookie-free images (inline, tap for full-screen lightbox)
      if (item.floor.imageUrls.length > 0) {
        Column({ space: DesignTokens.SPACE_SM }) {
          ForEach(item.floor.imageUrls, (imgUrl: string) => {
            AuthenticatedImageView({
              imageUrl: imgUrl,
              filename: imgUrl.substring(imgUrl.lastIndexOf('/') + 1),
              onOpenFullScreen: (pm: image.PixelMap, label: string) => {
                this.lightboxPixelMap = pm;
                this.lightboxLabel = label;
              }
            })
          }, (imgUrl: string) => `${item.floor.postId}_${imgUrl}`)
        }
        .width('100%')
      }

      // Non-image attachments
      if (this.nonImageAttachments(item.floor).length > 0) {
        Column({ space: 6 }) {
          ForEach(this.nonImageAttachments(item.floor), (att: PostAttachment) => {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.paperclip'))
                .fontSize(14)
                .fontColor([$r('sys.color.icon_secondary')])
              Text(att.filename)
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(10)
          }, (att: PostAttachment) => `${item.floor.postId}_${att.id}`)
        }
        .width('100%')
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding(DesignTokens.SPACE_MD)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border(item.depth > 0 ? { width: { left: 3 }, color: $r('sys.color.brand') } : { width: 0 })
    .borderRadius(DesignTokens.RADIUS_CARD)
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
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

          Text(this.boardName.length > 0 ? this.boardName : $r('app.string.thread_detail_title'))
            .fontSize(DesignTokens.scaledFont(16, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .onClick(() => {
              if (this.boardSlug.length > 0) {
                this.onOpenBoard({
                  id: this.boardSlug,
                  slug: this.boardSlug,
                  name: this.boardName.length > 0 ? this.boardName : this.boardSlug,
                  zoneId: '',
                  zoneName: '',
                  description: ''
                });
              }
            })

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
            SymbolGlyph($r('sys.symbol.link'))
              .fontSize(18)
              .fontColor([$r('sys.color.icon_primary')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText($r('app.string.thread_open_web'))
          .onClick(() => {
            this.onOpenWebFallback(this.activePath, this.threadTitle);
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
            // Title & controls card
            Column({ space: DesignTokens.SPACE_SM }) {
              Text(this.threadTitle.length > 0 ? this.threadTitle : this.activePath)
                .fontSize(DesignTokens.scaledFont(19, this.fontScale))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
                .lineHeight(DesignTokens.scaledFont(27, this.fontScale))
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)

              if (this.isSinglePost && this.fullTopicPath.length > 0) {
                Column({ space: 6 }) {
                  Text($r('app.string.thread_single_post_hint'))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                    .lineHeight(18)
                    .width('100%')
                  Button($r('app.string.thread_view_full_topic'), { type: ButtonType.Capsule })
                    .width('100%')
                    .height(38)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .backgroundColor($r('sys.color.brand'))
                    .fontColor($r('sys.color.font_on_primary'))
                    .onClick(() => {
                      this.openFullTopic();
                    })
                }
                .width('100%')
                .padding(10)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
              }

              if (this.isRefreshingInBackground) {
                Text($r('app.string.status_updating_cache'))
                  .fontSize(11)
                  .fontColor($r('sys.color.brand'))
                  .width('100%')
              }

              if (!this.isSinglePost && this.posts.length > 0) {
                Row({ space: 4 }) {
                  this.OpFilterPill($r('app.string.thread_filter_all'), false)
                  this.OpFilterPill($r('app.string.thread_filter_op'), true)
                }
                .width('100%')
                .padding(4)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)

                Row({ space: 4 }) {
                  this.LayoutPill($r('app.string.thread_layout_flat'), ThreadLayoutMode.FLAT)
                  this.LayoutPill($r('app.string.thread_layout_tree'), ThreadLayoutMode.TREE)
                }
                .width('100%')
                .padding(4)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)

                if (this.layoutMode === ThreadLayoutMode.FLAT) {
                  Text($r('app.string.thread_layout_hint_flat'))
                    .fontSize(11)
                    .fontColor($r('sys.color.font_tertiary'))
                    .padding({ left: 4 })
                    .width('100%')
                } else if (this.nestedReplyCount() > 0) {
                  Row({ space: 0 }) {
                    Text($r('app.string.thread_layout_hint_tree_prefix'))
                      .fontSize(11)
                      .fontColor($r('sys.color.brand'))
                    Text(`${this.nestedReplyCount()}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('sys.color.brand'))
                    Text($r('app.string.thread_layout_hint_tree_nested_suffix'))
                      .fontSize(11)
                      .fontColor($r('sys.color.brand'))
                  }
                  .padding({ left: 4 })
                  .width('100%')
                } else {
                  Row({ space: 0 }) {
                    Text($r('app.string.thread_layout_hint_tree_prefix'))
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                    Text($r('app.string.thread_layout_hint_tree_none'))
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                  }
                  .padding({ left: 4 })
                  .width('100%')
                }
              }
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)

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
                  Button($r('app.string.thread_open_web'), { type: ButtonType.Capsule })
                    .height(36)
                    .fontSize(13)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .fontColor($r('sys.color.brand'))
                    .onClick(() => {
                      this.onOpenWebFallback(this.activePath, this.threadTitle);
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }

            if (this.isLoading && this.posts.length === 0) {
              Text($r('app.string.status_loading'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(DesignTokens.SPACE_LG)
            } else if (this.displayItems().length === 0) {
              Text(this.opOnly ? $r('app.string.thread_no_op_floors') : $r('app.string.thread_empty_floors'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(DesignTokens.SPACE_LG)
            } else {
              ForEach(this.displayItems(), (item: DisplayFloorItem) => {
                this.FloorCard(item)
              }, (item: DisplayFloorItem) => `${item.floor.postId}_${item.depth}_${this.layoutMode}`)
            }

            if (this.posts.length > 0 && !this.isSinglePost) {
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
                  Button(this.isLoadingMore ? $r('app.string.thread_loading_more') : $r('app.string.thread_load_more'),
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
                  Text($r('app.string.thread_no_more_floors'))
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

      // Full-screen lightbox overlay (does NOT release child-owned PixelMap!)
      if (this.lightboxPixelMap !== null) {
        Column() {
          Row({ space: DesignTokens.SPACE_SM }) {
            Text(this.lightboxLabel)
              .fontSize(13)
              .fontColor(Color.White)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(20)
                .fontColor([Color.White])
            }
            .width(40)
            .height(40)
            .backgroundColor('#66000000')
            .accessibilityText($r('app.string.thread_image_close'))
            .onClick(() => {
              this.lightboxPixelMap = null;
              this.lightboxLabel = '';
            })
          }
          .width('100%')
          .padding(DesignTokens.SPACE_MD)

          Image(this.lightboxPixelMap)
            .layoutWeight(1)
            .width('100%')
            .objectFit(ImageFit.Contain)
            .padding(DesignTokens.SPACE_MD)
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#E6000000')
        .onClick(() => {
          this.lightboxPixelMap = null;
          this.lightboxLabel = '';
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
