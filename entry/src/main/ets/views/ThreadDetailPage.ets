import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { systemShare } from '@kit.ShareKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FEED_REFRESH_VERSION,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_IS_DARK_MODE,
  APP_STORAGE_THREAD_FEED,
  APP_STORAGE_THREAD_LAYOUT,
  APP_STORAGE_TRANSLATION_CONFIGURED,
  APP_STORAGE_TRANSLATION_ENABLED,
  APP_STORAGE_TRANSLATION_TARGET,
  AppError,
  AppErrorCode,
  AuthState,
  BoardFeedMode,
  BoardInfo,
  BreakpointHelper,
  BreakpointType,
  CorpusDirectory,
  FontScaleLevel,
  OfflineThreadRecord,
  PostAttachment,
  PostFloor,
  PostReactionResult,
  ReportCategory,
  SafeLogger,
  ThreadDetailPage,
  ThreadLayoutMode,
  TranslationResult
} from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { DesignTokens, GlassSurfaceHelper } from '@pkubbs/common_ui';
import { BbsHtmlToBlocks, CachedDataResult, DisplayFloorItem, ThreadTreeBuilder } from '@pkubbs/bbs_datasource';
import { ComposeRouteParam, ThreadRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';
import { AuthenticatedImageView } from './AuthenticatedImageView';
import { AvatarImageView } from './AvatarImageView';
import { FloorActionWheelOverlay } from './FloorActionWheelOverlay';
import { RichBlocksView } from './RichBlocksView';

const REFRESH_COOLDOWN_MS: number = 3000;

@Component
export struct ThreadDetailPageView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageLink(APP_STORAGE_THREAD_LAYOUT) layoutMode: ThreadLayoutMode = ThreadLayoutMode.FLAT;
  @StorageProp(APP_STORAGE_THREAD_FEED) threadFeedMode: BoardFeedMode = BoardFeedMode.CONTINUOUS;
  @StorageProp(APP_STORAGE_IS_DARK_MODE) isDarkMode: boolean = false;
  @StorageProp(APP_STORAGE_FEED_REFRESH_VERSION) @Watch('onExternalRefresh') feedRefreshVersion: number = 0;
  @StorageProp(APP_STORAGE_TRANSLATION_ENABLED) translationEnabled: boolean = false;
  @StorageProp(APP_STORAGE_TRANSLATION_CONFIGURED) translationConfigured: boolean = false;
  @StorageProp(APP_STORAGE_TRANSLATION_TARGET) translationTarget: string = 'en';
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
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
  @State topicId: string = '';
  @State threadCanReply: boolean = true;
  @State threadLocked: boolean = false;
  @State threadNoReply: boolean = false;
  @State boardAnonymous: boolean = false;
  @State posts: PostFloor[] = [];
  @State currentPage: number = 1;
  @State totalPages: number = 1;
  @State hasMore: boolean = false;
  @State opOnly: boolean = false;
  @State isFavorited: boolean = false;
  @State isLoading: boolean = false;
  @State isPullRefreshing: boolean = false;
  @State isRefreshingInBackground: boolean = false;
  @State isLoadingMore: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  @State statusToast: ResourceStr | string = '';
  @State lightboxPixelMap: image.PixelMap | null = null;
  @State lightboxLabel: string = '';
  @State lightboxHasBytes: boolean = false;
  private lightboxUrl: string = '';
  private lightboxBytes: ArrayBuffer | null = null;

  // Offline reading, history resume, jump-to-floor & ASCII monospace (M3.2)
  @State isSavedOffline: boolean = false;
  @State isSavingOffline: boolean = false;
  @State offlineLoadedNotice: boolean = false;
  @State asciiMonospace: boolean = false;
  @State resumeFloorNumber: number = -1;
  @State showJumpModal: boolean = false;
  @State showToolsMenu: boolean = false;
  @State deleteTargetFloor: PostFloor | null = null;
  @State jumpFloorInput: string = '';
  @State jumpPageInput: string = '';

  // 6-Action Radial Wheel & Opaque Action Modals
  @State wheelFloor: PostFloor | null = null;
  @State wheelAnchorX: number = 0;
  @State wheelAnchorY: number = 0;
  @State rootWidth: number = 360;
  @State rootHeight: number = 780;
  @State rootWindowX: number = 0;
  @State rootWindowY: number = 0;
  @State isActionBusy: boolean = false;

  @State reportTargetFloor: PostFloor | null = null;
  @State reportCategories: ReportCategory[] = [];
  @State reportSelectedKey: string = '';
  @State reportNote: string = '';
  @State reportLoading: boolean = false;
  @State reportError: ResourceStr | string = '';

  @State reprintTargetFloor: PostFloor | null = null;
  @State reprintBoardInput: string = '';
  @State reprintError: ResourceStr | string = '';

  @State corpusTargetFloor: PostFloor | null = null;
  @State corpusDirs: CorpusDirectory[] = [];
  @State corpusSelectedId: string = '';
  @State corpusLoading: boolean = false;
  @State corpusEmpty: boolean = false;
  @State corpusError: ResourceStr | string = '';

  // On-demand Thread Translation state (M3.1)
  @State showTranslated: boolean = false;
  @State isTranslating: boolean = false;
  @State translatedTitle: string = '';
  @State translatedBodies: Record<string, string> = {};
  @State translationVersion: number = 0;

  private lastRefreshAt: number = 0;
  private toastTimerId: number = -1;
  private listScroller: ListScroller = new ListScroller();
  private historySaveTimerId: number = -1;
  private pendingHistoryFloor: number = 1;
  private firstHistoryRecorded: boolean = false;
  onBack: () => void = () => {};
  onOpenBoard: (board: BoardInfo) => void = () => {};
  onOpenWebFallback: (path: string, title: string) => void = () => {};
  onOpenCompose: (param: ComposeRouteParam) => void = () => {};
  onRequireLogin: () => void = () => {};

  private onExternalRefresh(): void {
    if (this.activePath.length > 0 && this.feedRefreshVersion > 0) {
      this.lastRefreshAt = 0;
      this.loadPage(1, true, true);
    }
  }

  private showToast(msg: ResourceStr | string): void {
    this.statusToast = msg;
    if (this.toastTimerId >= 0) {
      clearTimeout(this.toastTimerId);
    }
    this.toastTimerId = setTimeout(() => {
      this.statusToast = '';
      this.toastTimerId = -1;
    }, 2400);
  }

  private async toggleTranslation(): Promise<void> {
    if (this.isTranslating) {
      return;
    }
    if (this.showTranslated) {
      this.showTranslated = false;
      return;
    }
    if (!this.translationEnabled || !this.translationConfigured) {
      return;
    }
    this.isTranslating = true;
    try {
      const targetLang: string = this.translationTarget.length > 0 ? this.translationTarget : 'en';
      if (this.threadTitle.trim().length > 0 && this.translatedTitle.length === 0) {
        const titleRes: TranslationResult = await AppServices.translationProvider.translate({
          text: this.threadTitle,
          sourceLang: 'auto',
          targetLang: targetLang
        });
        this.translatedTitle = titleRes.translatedText;
      }
      const nextMap: Record<string, string> = {};
      const existingKeys: string[] = Object.keys(this.translatedBodies);
      for (let i = 0; i < existingKeys.length; i++) {
        nextMap[existingKeys[i]] = this.translatedBodies[existingKeys[i]];
      }
      for (let i = 0; i < this.posts.length; i++) {
        const p: PostFloor = this.posts[i];
        if (p.bodyText.trim().length === 0) {
          continue;
        }
        if (nextMap[p.postId] !== undefined && nextMap[p.postId].length > 0) {
          continue;
        }
        const res: TranslationResult = await AppServices.translationProvider.translate({
          text: p.bodyText,
          sourceLang: 'auto',
          targetLang: targetLang
        });
        nextMap[p.postId] = res.translatedText;
      }
      this.translatedBodies = nextMap;
      this.translationVersion++;
      this.showTranslated = true;
    } catch (err) {
      SafeLogger.warn(`Thread translation failed: ${String(err)}`);
      this.showToast($r('app.string.thread_translate_failed'));
    } finally {
      this.isTranslating = false;
    }
  }

  private displayFloorBody(floor: PostFloor): string {
    if (this.showTranslated) {
      const tr: string | undefined = this.translatedBodies[floor.postId];
      if (tr !== undefined && tr.length > 0) {
        return tr;
      }
    }
    return floor.bodyText;
  }

  private openWheelAt(floor: PostFloor, event: ClickEvent): void {
    if (this.isSinglePost) {
      return;
    }
    this.wheelAnchorX = event.windowX - this.rootWindowX;
    this.wheelAnchorY = event.windowY - this.rootWindowY;
    this.wheelFloor = floor;
  }

  private canReplyToFloor(floor: PostFloor): boolean {
    const fallbackMatch: boolean = /\/topics\/(\d+)/.test(
      this.fullTopicPath.length > 0 ? this.fullTopicPath : this.activePath
    );
    return !this.isSinglePost && this.threadCanReply && floor.canReply !== false &&
      (this.topicId.length > 0 || fallbackMatch);
  }

  private openReplyCompose(floor: PostFloor | null): void {
    const fallbackTopicMatch: RegExpExecArray | null = /\/topics\/(\d+)/.exec(
      this.fullTopicPath.length > 0 ? this.fullTopicPath : this.activePath
    );
    const resolvedTopicId: string = this.topicId.length > 0
      ? this.topicId
      : (fallbackTopicMatch !== null ? fallbackTopicMatch[1] : '');
    if (resolvedTopicId.length === 0) {
      return;
    }
    this.onOpenCompose({
      mode: 'reply',
      boardSlug: this.boardSlug,
      boardName: this.boardName,
      boardAnonymous: this.boardAnonymous,
      topicId: resolvedTopicId,
      threadDetailPath: this.activePath,
      originalTitle: this.threadTitle,
      parentPostId: floor !== null ? floor.postId : '',
      parentFloorNumber: floor !== null ? floor.floorNumber : -1,
      parentAuthor: floor !== null ? floor.author : '',
      parentSnippet: floor !== null ? floor.bodyText.substring(0, 120) : ''
    });
  }

  aboutToAppear(): void {
    this.activePath = this.threadParam.detailPath;
    this.threadTitle = this.threadParam.title;
    this.boardSlug = this.threadParam.boardSlug;
    this.boardName = this.threadParam.boardName;
    this.syncFavoriteState();
    this.loadInitialWithCache();
  }

  aboutToDisappear(): void {
    if (this.toastTimerId >= 0) {
      clearTimeout(this.toastTimerId);
      this.toastTimerId = -1;
    }
    if (this.historySaveTimerId >= 0) {
      clearTimeout(this.historySaveTimerId);
      this.historySaveTimerId = -1;
    }
    AppServices.bbsHttpClient.cancelPendingImages();
  }

  private getImageExtension(label: string, url: string): string {
    const candidate: string = (label.length > 0 ? label : url).toLowerCase().split('?')[0].split('#')[0];
    if (candidate.endsWith('.png')) {
      return 'png';
    }
    if (candidate.endsWith('.webp')) {
      return 'webp';
    }
    if (candidate.endsWith('.gif')) {
      return 'gif';
    }
    return 'jpg';
  }

  private openLightbox(pm: image.PixelMap, label: string, imageUrl: string, rawBytes: ArrayBuffer | null): void {
    this.wheelFloor = null;
    this.lightboxBytes = rawBytes;
    this.lightboxUrl = imageUrl;
    this.lightboxLabel = label;
    this.lightboxHasBytes = rawBytes !== null && rawBytes.byteLength > 0;
    this.lightboxPixelMap = pm;
  }

  private closeLightbox(): void {
    this.lightboxPixelMap = null;
    this.lightboxLabel = '';
    this.lightboxUrl = '';
    this.lightboxBytes = null;
    this.lightboxHasBytes = false;
  }

  private async saveLightboxImageToGallery(): Promise<void> {
    const bytes: ArrayBuffer | null = this.lightboxBytes;
    if (bytes === null || bytes.byteLength === 0) {
      this.showToast($r('app.string.image_save_failed'));
      return;
    }
    let file: fileIo.File | null = null;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const helper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const ext: string = this.getImageExtension(this.lightboxLabel, this.lightboxUrl);
      const assetUri: string = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, ext);
      file = fileIo.openSync(assetUri, fileIo.OpenMode.READ_WRITE);
      fileIo.writeSync(file.fd, bytes);
      this.showToast($r('app.string.image_saved_toast'));
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`SaveButton gallery write failed: code=${bizErr.code}`);
      this.showToast($r('app.string.image_save_failed'));
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_closeErr) {
          // Ignore close failure
        }
      }
    }
  }

  private async shareLightboxImage(): Promise<void> {
    const bytes: ArrayBuffer | null = this.lightboxBytes;
    if (bytes === null || bytes.byteLength === 0) {
      this.showToast($r('app.string.image_share_failed'));
      return;
    }
    let file: fileIo.File | null = null;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const ext: string = this.getImageExtension(this.lightboxLabel, this.lightboxUrl);
      const tempPath: string = `${ctx.cacheDir}/pkubbs_share_${Date.now()}.${ext}`;
      file = fileIo.openSync(tempPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, bytes);
      fileIo.closeSync(file);
      file = null;

      let utd: string = uniformTypeDescriptor.UniformDataType.IMAGE;
      if (ext === 'png') {
        utd = uniformTypeDescriptor.UniformDataType.PNG;
      } else if (ext === 'jpg') {
        utd = uniformTypeDescriptor.UniformDataType.JPEG;
      }
      const shareData: systemShare.SharedData = new systemShare.SharedData({
        utd: utd,
        uri: fileUri.getUriFromPath(tempPath),
        title: this.lightboxLabel.length > 0 ? this.lightboxLabel : 'PKUBBS Image',
        label: 'IMAGE'
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
      await controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Share lightbox image failed: code=${bizErr.code}`);
      this.showToast($r('app.string.image_share_failed'));
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_closeErr) {
          // Ignore close failure
        }
      }
    }
  }

  private scheduleHistoryUpdate(startListIndex: number): void {
    const items: DisplayFloorItem[] = this.displayItems();
    if (items.length === 0 || this.activePath.length === 0) {
      return;
    }
    const floorIdx: number = Math.max(0, Math.min(items.length - 1, startListIndex - 1));
    const floorNum: number = Math.max(1, items[floorIdx].floor.floorNumber);
    this.pendingHistoryFloor = floorNum;
    if (this.historySaveTimerId >= 0) {
      clearTimeout(this.historySaveTimerId);
    }
    this.historySaveTimerId = setTimeout(() => {
      this.historySaveTimerId = -1;
      AppServices.readingHistoryStore.updateProgress(
        this.activePath,
        this.pendingHistoryFloor,
        this.posts.length
      );
      AppServices.bumpHistoryVersion();
    }, 600);
  }

  private async recordInitialHistory(): Promise<void> {
    if (this.firstHistoryRecorded || this.activePath.length === 0 || this.posts.length === 0) {
      return;
    }
    this.firstHistoryRecorded = true;
    const opAuthor: string = this.posts.length > 0 ? this.posts[0].author : this.threadParam.author;
    const startFloor: number = this.resumeFloorNumber > 1 ? this.resumeFloorNumber : 1;
    await AppServices.readingHistoryStore.upsert({
      detailPath: this.activePath,
      title: this.threadTitle.length > 0 ? this.threadTitle : this.activePath,
      boardSlug: this.boardSlug,
      boardName: this.boardName.length > 0 ? this.boardName : this.boardSlug,
      author: opAuthor,
      lastFloor: startFloor,
      totalFloors: this.posts.length,
      lastReadAt: Date.now()
    });
    AppServices.bumpHistoryVersion();
  }

  private jumpToFloorNumber(targetFloor: number): void {
    const items: DisplayFloorItem[] = this.displayItems();
    if (items.length === 0) {
      return;
    }
    let bestIdx: number = -1;
    for (let i = 0; i < items.length; i++) {
      if (items[i].floor.floorNumber === targetFloor) {
        bestIdx = i;
        break;
      }
      if (bestIdx < 0 && items[i].floor.floorNumber > targetFloor) {
        bestIdx = i;
      }
    }
    if (bestIdx < 0) {
      bestIdx = items.length - 1;
    }
    this.listScroller.scrollToIndex(bestIdx + 1, true, ScrollAlign.START);
  }

  private async toggleSaveOffline(): Promise<void> {
    if (this.isSavingOffline || this.activePath.length === 0 || this.posts.length === 0) {
      return;
    }
    if (this.isSavedOffline) {
      const urls: string[] = this.collectAllImageUrls();
      await AppServices.offlineThreadsStore.removeThread(this.activePath);
      await AppServices.offlineMediaStore.removeImages(urls);
      this.isSavedOffline = false;
      this.offlineLoadedNotice = false;
      AppServices.bumpOfflineVersion();
      this.showToast($r('app.string.offline_removed_toast'));
      return;
    }
    this.isSavingOffline = true;
    try {
      const urls: string[] = this.collectAllImageUrls();
      let totalImageBytes: number = 0;
      let savedImageCount: number = 0;
      for (let i = 0; i < urls.length; i++) {
        const url: string = urls[i];
        try {
          if (AppServices.offlineMediaStore.hasImage(url)) {
            savedImageCount++;
            continue;
          }
          const bbsResolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, url);
          let buf: ArrayBuffer | null = null;
          if (bbsResolved !== null) {
            buf = await AppServices.bbsHttpClient.getBytes(bbsResolved);
          } else if (url.toLowerCase().startsWith('https://')) {
            buf = await AppServices.unauthenticatedHttpClient.getBytes(url);
          }
          if (buf !== null && buf.byteLength > 0) {
            const ok: boolean = await AppServices.offlineMediaStore.saveImageBytes(url, buf);
            if (ok) {
              savedImageCount++;
              totalImageBytes += buf.byteLength;
            }
          }
        } catch (_imgErr) {
          // Best-effort offline image caching; continue remaining images
        }
      }

      const snapshot: ThreadDetailPage = {
        title: this.threadTitle,
        boardSlug: this.boardSlug,
        boardName: this.boardName,
        detailPath: this.activePath,
        fullTopicPath: this.fullTopicPath,
        isSinglePost: this.isSinglePost,
        posts: this.posts,
        currentPage: this.currentPage,
        totalPages: this.totalPages,
        hasMore: this.hasMore,
        fetchedAt: Date.now(),
        topicId: this.topicId,
        canReply: this.threadCanReply,
        locked: this.threadLocked,
        noReply: this.threadNoReply,
        boardAnonymous: this.boardAnonymous
      };
      const payloadJson: string = JSON.stringify(snapshot);
      const opAuthor: string = this.posts.length > 0 ? this.posts[0].author : this.threadParam.author;
      const saved: boolean = await AppServices.offlineThreadsStore.saveThread({
        detailPath: this.activePath,
        title: this.threadTitle.length > 0 ? this.threadTitle : this.activePath,
        boardSlug: this.boardSlug,
        boardName: this.boardName.length > 0 ? this.boardName : this.boardSlug,
        author: opAuthor,
        postCount: this.posts.length,
        imageCount: savedImageCount,
        bytes: payloadJson.length + totalImageBytes,
        savedAt: Date.now(),
        payloadJson: payloadJson
      });
      if (saved) {
        this.isSavedOffline = true;
        AppServices.bumpOfflineVersion();
        this.showToast($r('app.string.offline_saved_toast'));
      } else {
        this.showToast($r('app.string.error_load_failed'));
      }
    } catch (err) {
      SafeLogger.warn(`Save offline failed: ${String(err)}`);
      this.showToast($r('app.string.error_load_failed'));
    } finally {
      this.isSavingOffline = false;
    }
  }

  private collectAllImageUrls(): string[] {
    const seen: Set<string> = new Set<string>();
    const out: string[] = [];
    for (let i = 0; i < this.posts.length; i++) {
      const urls: string[] = this.posts[i].imageUrls;
      for (let j = 0; j < urls.length; j++) {
        if (urls[j].length > 0 && !seen.has(urls[j])) {
          seen.add(urls[j]);
          out.push(urls[j]);
        }
      }
    }
    return out;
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
    this.topicId = res.topicId ?? '';
    this.threadLocked = res.locked ?? false;
    this.threadNoReply = res.noReply ?? false;
    this.threadCanReply = res.canReply !== false && !this.threadLocked && !this.threadNoReply;
    this.boardAnonymous = res.boardAnonymous ?? false;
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
    const existingHistory = await AppServices.readingHistoryStore.get(this.activePath);
    if (existingHistory !== null && existingHistory.lastFloor > 1) {
      this.resumeFloorNumber = existingHistory.lastFloor;
    }
    const offlineRecord: OfflineThreadRecord | null =
      await AppServices.offlineThreadsStore.getThread(this.activePath);
    if (offlineRecord !== null && offlineRecord.payloadJson.length > 0) {
      try {
        const snapshot: ThreadDetailPage = JSON.parse(offlineRecord.payloadJson) as ThreadDetailPage;
        this.applyDetailPage(snapshot, true);
        this.isSavedOffline = true;
        this.offlineLoadedNotice = true;
        this.recordInitialHistory();
        return;
      } catch (_parseErr) {
        SafeLogger.warn('Offline snapshot parse failed; falling back to cache/network');
      }
    }
    this.isSavedOffline = await AppServices.offlineThreadsStore.isSaved(this.activePath);
    const cached: CachedDataResult<ThreadDetailPage> | null =
      await AppServices.bbsRepository.getCachedThreadDetailPage(this.activePath, 1);
    if (cached !== null) {
      this.applyDetailPage(cached.data, true);
      this.recordInitialHistory();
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
      this.offlineLoadedNotice = false;
      this.applyDetailPage(res, replace);
      this.recordInitialHistory();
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
      this.isPullRefreshing = false;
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

  private updateFloorReactionLocal(postId: string, result: PostReactionResult): void {
    const next: PostFloor[] = [];
    for (let i = 0; i < this.posts.length; i++) {
      const f: PostFloor = this.posts[i];
      if (f.postId === postId) {
        next.push({
          postId: f.postId,
          floorNumber: f.floorNumber,
          author: f.author,
          avatarUrl: f.avatarUrl,
          isOp: f.isOp,
          timestamp: f.timestamp,
          ipRegion: f.ipRegion,
          bodyText: f.bodyText,
          quotedText: f.quotedText,
          parentPostId: f.parentPostId,
          rootPostId: f.rootPostId,
          likes: result.likes,
          dislikes: result.dislikes,
          imageUrls: f.imageUrls,
          attachments: f.attachments,
          canReply: f.canReply,
          postTitle: f.postTitle,
          userReaction: result.reaction,
          canReact: f.canReact,
          showReactions: f.showReactions
        });
      } else {
        next.push(f);
      }
    }
    this.posts = next;
  }

  private async handleReaction(floor: PostFloor, kind: string): Promise<void> {
    if (this.isActionBusy) {
      return;
    }
    const targetVal: string = floor.userReaction === kind ? 'none' : kind;
    this.isActionBusy = true;
    this.wheelFloor = null;
    try {
      const res: PostReactionResult = await AppServices.bbsRepository.reactToPost(floor.postId, targetVal);
      this.updateFloorReactionLocal(floor.postId, res);
      if (res.reaction === 'like') {
        this.showToast($r('app.string.floor_liked_toast'));
      } else if (res.reaction === 'dislike') {
        this.showToast($r('app.string.floor_disliked_toast'));
      } else {
        this.showToast($r('app.string.floor_reaction_cleared'));
      }
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.showToast($r('app.string.error_session_expired'));
      } else {
        SafeLogger.warn(`Reaction failed: ${String(err)}`);
        this.showToast(err instanceof AppError ? err.message : $r('app.string.error_load_failed'));
      }
    } finally {
      this.isActionBusy = false;
    }
  }

  private async openReportModal(floor: PostFloor): Promise<void> {
    this.wheelFloor = null;
    this.reportTargetFloor = floor;
    this.reportNote = '';
    this.reportSelectedKey = '';
    this.reportError = '';
    this.reportLoading = true;
    try {
      const cats: ReportCategory[] = await AppServices.bbsRepository.getReportCategories();
      this.reportCategories = cats;
      if (cats.length > 0) {
        this.reportSelectedKey = cats[0].key;
      }
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.reportError = $r('app.string.error_session_expired');
      } else {
        this.reportError = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.reportLoading = false;
    }
  }

  private async submitReport(): Promise<void> {
    const floor: PostFloor | null = this.reportTargetFloor;
    if (floor === null || this.isActionBusy || this.reportSelectedKey.length === 0) {
      return;
    }
    this.isActionBusy = true;
    this.reportError = '';
    try {
      const repeated: boolean =
        await AppServices.bbsRepository.reportPost(floor.postId, this.reportSelectedKey, this.reportNote);
      this.reportTargetFloor = null;
      this.showToast(repeated ? $r('app.string.report_repeated_toast') : $r('app.string.report_success_toast'));
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.reportError = $r('app.string.error_session_expired');
      } else {
        this.reportError = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.isActionBusy = false;
    }
  }

  private openReprintModal(floor: PostFloor): void {
    this.wheelFloor = null;
    this.reprintTargetFloor = floor;
    this.reprintBoardInput = '';
    this.reprintError = '';
  }

  private async submitReprint(): Promise<void> {
    const floor: PostFloor | null = this.reprintTargetFloor;
    if (floor === null || this.isActionBusy || this.reprintBoardInput.trim().length === 0) {
      return;
    }
    this.isActionBusy = true;
    this.reprintError = '';
    try {
      await AppServices.bbsRepository.reprintPost(floor.postId, this.reprintBoardInput.trim());
      this.reprintTargetFloor = null;
      this.showToast($r('app.string.reprint_success_toast'));
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.reprintError = $r('app.string.error_session_expired');
      } else {
        this.reprintError = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.isActionBusy = false;
    }
  }

  private async openCorpusModal(floor: PostFloor): Promise<void> {
    this.wheelFloor = null;
    this.corpusTargetFloor = floor;
    this.corpusDirs = [];
    this.corpusSelectedId = '';
    this.corpusEmpty = false;
    this.corpusError = '';
    this.corpusLoading = true;
    try {
      const dirs: CorpusDirectory[] = await AppServices.bbsRepository.getCorpusDirectories();
      this.corpusDirs = dirs;
      if (dirs.length === 0) {
        this.corpusEmpty = true;
      } else {
        this.corpusSelectedId = dirs[0].id;
      }
    } catch (err) {
      if (err instanceof AppError && err.message === 'NO_CORPUS') {
        this.corpusEmpty = true;
      } else if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.corpusError = $r('app.string.error_session_expired');
      } else {
        this.corpusError = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.corpusLoading = false;
    }
  }

  private async submitCorpus(): Promise<void> {
    const floor: PostFloor | null = this.corpusTargetFloor;
    if (floor === null || this.isActionBusy || this.corpusSelectedId.length === 0) {
      return;
    }
    this.isActionBusy = true;
    this.corpusError = '';
    try {
      const titleFallback: string = (floor.postTitle ?? '').length > 0
        ? (floor.postTitle as string)
        : (this.threadTitle.length > 0 ? this.threadTitle : `#${floor.floorNumber}`);
      await AppServices.bbsRepository.addPostToCorpus(floor.postId, titleFallback, this.corpusSelectedId);
      this.corpusTargetFloor = null;
      this.showToast($r('app.string.corpus_success_toast'));
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.corpusError = $r('app.string.error_session_expired');
      } else {
        this.corpusError = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.isActionBusy = false;
    }
  }

  private rootPostIdForQuote(): string {
    if (this.posts.length === 0) {
      return '';
    }
    return this.posts[0].rootPostId.length > 0 ? this.posts[0].rootPostId : this.posts[0].postId;
  }

  private shouldShowQuotedBlock(item: DisplayFloorItem): boolean {
    if (item.floor.quotedText.length === 0) {
      return false;
    }
    if (this.layoutMode === ThreadLayoutMode.FLAT) {
      return true;
    }
    // In Tree mode, suppress redundant quotes for nested replies and replies targeting the main OP floor
    const rootId: string = this.rootPostIdForQuote();
    return item.depth === 0 && item.floor.parentPostId.length > 0 && item.floor.parentPostId !== rootId;
  }

  private canEditFloor(floor: PostFloor): boolean {
    if (this.isSinglePost || floor.deleted === true) {
      return false;
    }
    if (floor.canEdit === true) {
      return true;
    }
    const me: string = AppServices.currentUserProfile?.nickname ?? '';
    return me.length > 0 && floor.author === me && floor.marked !== true;
  }

  private canDeleteFloor(floor: PostFloor): boolean {
    if (this.isSinglePost || floor.deleted === true || floor.undeletable === true) {
      return false;
    }
    if (floor.canDelete === true) {
      return true;
    }
    const me: string = AppServices.currentUserProfile?.nickname ?? '';
    return me.length > 0 && floor.author === me;
  }

  private openEditCompose(floor: PostFloor): void {
    const fallbackTopicMatch: RegExpExecArray | null = /\/topics\/(\d+)/.exec(
      this.fullTopicPath.length > 0 ? this.fullTopicPath : this.activePath
    );
    const resolvedTopicId: string = this.topicId.length > 0
      ? this.topicId
      : (fallbackTopicMatch !== null ? fallbackTopicMatch[1] : '');
    this.onOpenCompose({
      mode: 'edit',
      boardSlug: this.boardSlug,
      boardName: this.boardName,
      boardAnonymous: this.boardAnonymous,
      topicId: resolvedTopicId,
      threadDetailPath: this.activePath,
      originalTitle: floor.postTitle ?? this.threadTitle,
      parentPostId: '',
      parentFloorNumber: -1,
      parentAuthor: '',
      parentSnippet: '',
      editPostId: floor.postId
    });
  }

  private async confirmDeleteFloor(): Promise<void> {
    const target: PostFloor | null = this.deleteTargetFloor;
    if (target === null || this.isActionBusy) {
      return;
    }
    this.isActionBusy = true;
    try {
      await AppServices.bbsRepository.deletePost(target.postId);
      this.deleteTargetFloor = null;
      this.showToast($r('app.string.floor_delete_success'));
      this.lastRefreshAt = 0;
      await this.loadPage(1, true, true);
    } catch (err) {
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
        this.showToast($r('app.string.error_session_expired'));
      } else {
        SafeLogger.warn(`Delete post failed: ${String(err)}`);
        this.showToast(err instanceof AppError ? err.message : $r('app.string.error_load_failed'));
      }
      this.deleteTargetFloor = null;
    } finally {
      this.isActionBusy = false;
    }
  }

  private handleRichLinkTap(url: string): void {
    const trimmed: string = url.trim();
    if (trimmed.length === 0) {
      return;
    }
    const lower: string = trimmed.toLowerCase();
    if (lower.startsWith('/topics/') || lower.startsWith('/posts/') ||
      lower.startsWith('https://bbs.pku.edu.cn/topics/') ||
      lower.startsWith('https://bbs.pku.edu.cn/posts/')) {
      const rel: string = lower.startsWith('https://bbs.pku.edu.cn')
        ? trimmed.substring('https://bbs.pku.edu.cn'.length)
        : trimmed;
      this.activePath = rel;
      this.posts = [];
      this.lastRefreshAt = 0;
      this.loadInitialWithCache();
      return;
    }
    this.onOpenWebFallback(trimmed, this.threadTitle);
  }

  @Builder
  private FloorCard(item: DisplayFloorItem) {
    Row() {
      if (item.depth > 0) {
        Column()
          .width(item.depth * 12)
      }

      Column({ space: DesignTokens.SPACE_SM }) {
        // Floor metadata row with avatar, floor badge, author, and combined Like | Dislike pill (#2)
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

          // Combined Like | Dislike status pill (#2)
          if (item.floor.showReactions !== false) {
            Row({ space: 6 }) {
              Row({ space: 2 }) {
                SymbolGlyph(item.floor.userReaction === 'like'
                  ? $r('sys.symbol.hand_thumbsup_fill')
                  : $r('sys.symbol.hand_thumbsup'))
                  .fontSize(12)
                  .fontColor([item.floor.userReaction === 'like'
                    ? $r('sys.color.brand')
                    : $r('sys.color.font_tertiary')])
                Text(`${item.floor.likes}`)
                  .fontSize(11)
                  .fontWeight(item.floor.userReaction === 'like' ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(item.floor.userReaction === 'like'
                    ? $r('sys.color.brand')
                    : $r('sys.color.font_tertiary'))
              }
              Text('|')
                .fontSize(10)
                .fontColor($r('sys.color.comp_divider'))
              Row({ space: 2 }) {
                SymbolGlyph(item.floor.userReaction === 'dislike'
                  ? $r('sys.symbol.hand_thumbsdown_fill')
                  : $r('sys.symbol.hand_thumbsdown'))
                  .fontSize(12)
                  .fontColor([item.floor.userReaction === 'dislike'
                    ? $r('sys.color.alert')
                    : $r('sys.color.font_tertiary')])
                Text(`${item.floor.dislikes}`)
                  .fontSize(11)
                  .fontWeight(item.floor.userReaction === 'dislike' ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(item.floor.userReaction === 'dislike'
                    ? $r('sys.color.alert')
                    : $r('sys.color.font_tertiary'))
              }
            }
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(DesignTokens.RADIUS_CAPSULE)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Parent reply connection badge: shown in Flat mode only
        if (this.layoutMode === ThreadLayoutMode.FLAT && item.parentFloorNumber >= 0 && item.floor.quotedText.length === 0) {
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

            if (item.parentSnippet.length > 0) {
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

        // Main floor text: rich HTML + offline KaTeX when available; plain/monospace/translated fallback
        if (!this.showTranslated && !this.asciiMonospace &&
          item.floor.bodyHtml !== undefined && item.floor.bodyHtml.length > 0) {
          RichBlocksView({
            blocks: BbsHtmlToBlocks.parseHtml(item.floor.bodyHtml),
            fontScale: this.fontScale,
            isDark: this.isDarkMode,
            showImagePlaceholders: false,
            baseFontSize: 15,
            onTapContent: (event: ClickEvent) => {
              this.openWheelAt(item.floor, event);
            },
            onTapLink: (url: string) => {
              this.handleRichLinkTap(url);
            }
          })
        } else if (item.floor.bodyText.length > 0) {
          Text(this.displayFloorBody(item.floor))
            .fontSize(DesignTokens.scaledFont(this.asciiMonospace ? 13 : 15, this.fontScale))
            .fontFamily(this.asciiMonospace ? 'monospace' : 'sans-serif')
            .fontColor($r('sys.color.font_primary'))
            .lineHeight(DesignTokens.scaledFont(this.asciiMonospace ? 19 : 24, this.fontScale))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
            .onClick((event: ClickEvent) => {
              this.openWheelAt(item.floor, event);
            })
        }

        // Indented quote block (suppressed in Tree mode for nested or OP-root replies — #5)
        if (this.shouldShowQuotedBlock(item)) {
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
              .onClick((event: ClickEvent) => {
                this.openWheelAt(item.floor, event);
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .border({ width: { left: 3 }, color: $r('sys.color.brand') })
          .borderRadius({ topRight: 10, bottomRight: 10, topLeft: 2, bottomLeft: 2 })
          .onClick((event: ClickEvent) => {
            this.openWheelAt(item.floor, event);
          })
        }

        // Authenticated / external cookie-free images (inline, tap for full-screen lightbox)
        if (item.floor.imageUrls.length > 0) {
          Column({ space: DesignTokens.SPACE_SM }) {
            ForEach(item.floor.imageUrls, (imgUrl: string) => {
              AuthenticatedImageView({
                imageUrl: imgUrl,
                filename: imgUrl.substring(imgUrl.lastIndexOf('/') + 1),
                onOpenFullScreen: (pm: image.PixelMap, label: string, imageUrl: string, rawBytes: ArrayBuffer | null) => {
                  this.openLightbox(pm, label, imageUrl, rawBytes);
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
      .onClick((event: ClickEvent) => {
        this.openWheelAt(item.floor, event);
      })
    }
    .width('100%')
  }

  private handleEscapeShortcut(): void {
    if (this.lightboxPixelMap !== null) {
      this.closeLightbox();
      return;
    }
    if (this.wheelFloor !== null) {
      this.wheelFloor = null;
      return;
    }
    if (this.showToolsMenu) {
      this.showToolsMenu = false;
      return;
    }
    if (this.deleteTargetFloor !== null) {
      if (!this.isActionBusy) {
        this.deleteTargetFloor = null;
      }
      return;
    }
    if (this.showJumpModal) {
      this.showJumpModal = false;
      return;
    }
    if (this.reportTargetFloor !== null) {
      if (!this.isActionBusy) {
        this.reportTargetFloor = null;
      }
      return;
    }
    if (this.reprintTargetFloor !== null) {
      if (!this.isActionBusy) {
        this.reprintTargetFloor = null;
      }
      return;
    }
    if (this.corpusTargetFloor !== null) {
      if (!this.isActionBusy) {
        this.corpusTargetFloor = null;
      }
      return;
    }
    this.onBack();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Layer 0: Full-bleed page chrome + scrolling content
      Column() {
        // Native top bar (#6 + #7 Option A): Back | Board | Star | OP/All | Flat/Tree | More (···)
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
            this.handleEscapeShortcut();
          })
          .onClick(() => {
            this.onBack();
          })

          Text(this.boardName.length > 0 || this.boardSlug.length > 0
            ? AppServices.boardLocaleService.localizeBoard(this.boardSlug, this.boardName, this.effectiveLang)
            : $r('app.string.thread_detail_title'))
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
            SymbolGlyph(this.opOnly ? $r('sys.symbol.person_fill') : $r('sys.symbol.person_2'))
              .fontSize(17)
              .fontColor([this.opOnly ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText(this.opOnly ? $r('app.string.thread_filter_op') : $r('app.string.thread_filter_all'))
          .onClick(() => {
            this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
              this.opOnly = !this.opOnly;
            });
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.layoutMode === ThreadLayoutMode.TREE
              ? $r('sys.symbol.indent_right')
              : $r('sys.symbol.list_bullet'))
              .fontSize(17)
              .fontColor([this.layoutMode === ThreadLayoutMode.TREE
                ? $r('sys.color.brand')
                : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .accessibilityText(this.layoutMode === ThreadLayoutMode.TREE
            ? $r('app.string.thread_layout_tree')
            : $r('app.string.thread_layout_flat'))
          .onClick(() => {
            this.setLayoutMode(this.layoutMode === ThreadLayoutMode.FLAT
              ? ThreadLayoutMode.TREE
              : ThreadLayoutMode.FLAT);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.dot_grid_1x2'))
              .fontSize(17)
              .fontColor([this.showToolsMenu ? $r('sys.color.font_on_primary') : $r('sys.color.icon_primary')])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.showToolsMenu ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.thread_more_tools'))
          .keyboardShortcut('r', [ModifierKey.CTRL], () => {
            this.loadPage(1, true, true);
          })
          .keyboardShortcut(FunctionKey.F5, [], () => {
            this.loadPage(1, true, true);
          })
          .keyboardShortcut(FunctionKey.DPAD_LEFT, [ModifierKey.CTRL], () => {
            if (this.currentPage > 1) {
              this.loadPage(this.currentPage - 1, true, false);
            }
          })
          .keyboardShortcut(FunctionKey.DPAD_RIGHT, [ModifierKey.CTRL], () => {
            if (this.currentPage < this.totalPages || this.hasMore) {
              this.loadPage(this.currentPage + 1, true, false);
            }
          })
          .onClick(() => {
            this.showToolsMenu = !this.showToolsMenu;
          })
        }
        .width('100%')
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

        Refresh({ refreshing: $$this.isPullRefreshing }) {
        List({ scroller: this.listScroller, space: DesignTokens.CARD_GAP }) {
          ListItem() {
            Column({ space: DesignTokens.CARD_GAP }) {
              // Clean Title Card (Option A: reading tools moved to top-right ··· glass popover)
              Column({ space: 8 }) {
                Text(this.showTranslated && this.translatedTitle.length > 0
                  ? this.translatedTitle
                  : (this.threadTitle.length > 0 ? this.threadTitle : this.activePath))
                  .fontSize(DesignTokens.scaledFont(19, this.fontScale))
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('sys.color.font_primary'))
                  .lineHeight(DesignTokens.scaledFont(27, this.fontScale))
                  .width('100%')
                  .copyOption(CopyOptions.LocalDevice)

                if (this.offlineLoadedNotice) {
                  Text($r('app.string.offline_viewing_banner'))
                    .fontSize(11)
                    .fontColor($r('sys.color.brand'))
                    .width('100%')
                }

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
                  Row({ space: 6 }) {
                    Text(this.opOnly ? $r('app.string.thread_filter_op') : $r('app.string.thread_filter_all'))
                      .fontSize(11)
                      .fontColor(this.opOnly ? $r('sys.color.brand') : $r('sys.color.font_tertiary'))
                    Text('·')
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                    Text(this.layoutMode === ThreadLayoutMode.TREE
                      ? $r('app.string.thread_layout_tree')
                      : $r('app.string.thread_layout_flat'))
                      .fontSize(11)
                      .fontColor(this.layoutMode === ThreadLayoutMode.TREE ? $r('sys.color.brand') : $r('sys.color.font_tertiary'))
                    if (this.showTranslated) {
                      Text('·')
                        .fontSize(11)
                        .fontColor($r('sys.color.font_tertiary'))
                      Text($r('app.string.thread_translated_badge'))
                        .fontSize(11)
                        .fontColor($r('sys.color.brand'))
                    } else if (this.layoutMode === ThreadLayoutMode.TREE && this.nestedReplyCount() > 0) {
                      Text('·')
                        .fontSize(11)
                        .fontColor($r('sys.color.font_tertiary'))
                      Row({ space: 0 }) {
                        Text(`${this.nestedReplyCount()}`)
                          .fontSize(11)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('sys.color.brand'))
                        Text($r('app.string.thread_layout_hint_tree_nested_suffix'))
                          .fontSize(11)
                          .fontColor($r('sys.color.brand'))
                      }
                    } else {
                      Text('·')
                        .fontSize(11)
                        .fontColor($r('sys.color.font_tertiary'))
                      Text($r('app.string.thread_tap_floor_hint'))
                        .fontSize(11)
                        .fontColor($r('sys.color.font_tertiary'))
                    }
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)

              // Dismissible Resume-at-Floor banner from ReadingHistoryStore
              if (this.resumeFloorNumber > 1 && this.posts.length > 0 && !this.isSinglePost) {
                Row({ space: DesignTokens.SPACE_SM }) {
                  SymbolGlyph($r('sys.symbol.book_pages'))
                    .fontSize(15)
                    .fontColor([$r('sys.color.brand')])
                  Row({ space: 2 }) {
                    Text($r('app.string.history_resume_prefix'))
                      .fontSize(12)
                      .fontColor($r('sys.color.font_primary'))
                    Text(`${this.resumeFloorNumber}`)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('sys.color.brand'))
                    Text($r('app.string.thread_floor_suffix'))
                      .fontSize(12)
                      .fontColor($r('sys.color.font_primary'))
                  }
                  .layoutWeight(1)
                  .onClick(() => {
                    const target: number = this.resumeFloorNumber;
                    this.resumeFloorNumber = -1;
                    this.jumpToFloorNumber(target);
                  })

                  Text($r('app.string.history_resume_go'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.brand'))
                    .onClick(() => {
                      const target: number = this.resumeFloorNumber;
                      this.resumeFloorNumber = -1;
                      this.jumpToFloorNumber(target);
                    })

                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontSize(14)
                    .fontColor([$r('sys.color.icon_secondary')])
                    .onClick(() => {
                      this.resumeFloorNumber = -1;
                    })
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .border({ width: 0.5, color: $r('sys.color.brand') })
                .borderRadius(12)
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
              }
            }
            .width('100%')
          }

          ForEach(this.displayItems(), (item: DisplayFloorItem) => {
            ListItem() {
              this.FloorCard(item)
            }
            .width('100%')
          }, (item: DisplayFloorItem) =>
            `${item.floor.postId}_${item.depth}_${this.layoutMode}_${item.floor.likes}_${item.floor.dislikes}_${item.floor.userReaction ?? 'none'}_${this.showTranslated ? 1 : 0}_${this.translationVersion}_${this.asciiMonospace ? 1 : 0}`)

          if (this.posts.length > 0 && !this.isSinglePost) {
            ListItem() {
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

          // Transparent bottom spacer so floating reply pill never creates a solid cutoff band
          ListItem() {
            Column()
              .width('100%')
              .height(96)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .constraintSize({ maxWidth: BreakpointHelper.maxReadWidthVp(this.currentBreakpoint) })
        .padding({
          left: DesignTokens.SPACE_MD,
          right: DesignTokens.SPACE_MD,
          top: DesignTokens.SPACE_MD,
          bottom: 0
        })
        .scrollBar(BreakpointHelper.isSplitCapable(this.currentBreakpoint) ? BarState.Auto : BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .onScrollIndex((start: number) => {
          this.scheduleHistoryUpdate(start);
        })
        .onReachEnd(() => {
          if (this.threadFeedMode === BoardFeedMode.CONTINUOUS &&
            this.hasMore && !this.isLoadingMore && !this.isLoading && !this.isSinglePost) {
            this.loadPage(this.currentPage + 1, false, false);
          }
        })
        }
        .layoutWeight(1)
        .width('100%')
        .onRefreshing(() => {
          this.lastRefreshAt = 0;
          this.loadPage(1, true, true);
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_secondary'))

      // Layer 1: Floating Frosted Glass Reply Capsule Pill (#6)
      if (!this.isSinglePost && this.posts.length > 0) {
        if (this.threadCanReply) {
          Row({ space: DesignTokens.SPACE_SM }) {
            SymbolGlyph($r('sys.symbol.square_and_pencil'))
              .fontSize(17)
              .fontColor([$r('sys.color.brand')])
            Text($r('app.string.thread_write_reply_hint'))
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.paperplane_fill'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
          }
          .width('90%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .height(48)
          .padding({ left: 18, right: 18 })
          .margin({ bottom: 14 })
          .borderRadius(24)
          .backgroundColor($r('app.color.glass_dock_bg'))
          .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
          .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
          .shadow({ radius: 18, color: '#33000000', offsetX: 0, offsetY: 5 })
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.openReplyCompose(null);
          })
        } else {
          Text($r('app.string.thread_reply_disabled'))
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .margin({ bottom: 14 })
            .borderRadius(DesignTokens.RADIUS_CAPSULE)
            .backgroundColor($r('app.color.glass_dock_bg'))
            .border({ width: 0.5, color: $r('app.color.glass_dock_border') })
        }
      }

      // Transient feedback toast pill
      if (this.statusToast !== '') {
        Text(this.statusToast)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_on_primary'))
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 72 })
          .backgroundColor('#D91A1F29')
          .borderRadius(DesignTokens.RADIUS_CAPSULE)
          .shadow({ radius: 12, color: '#40000000', offsetX: 0, offsetY: 4 })
      }

      // Layer 2: 6-Action Radial Floor Wheel Overlay (#5)
      if (this.wheelFloor !== null) {
        FloorActionWheelOverlay({
          floor: this.wheelFloor,
          canReply: this.canReplyToFloor(this.wheelFloor),
          canEdit: this.canEditFloor(this.wheelFloor),
          canDelete: this.canDeleteFloor(this.wheelFloor),
          busy: this.isActionBusy,
          anchorX: this.wheelAnchorX,
          anchorY: this.wheelAnchorY,
          containerWidth: this.rootWidth,
          containerHeight: this.rootHeight,
          onLike: () => {
            if (this.wheelFloor !== null) {
              this.handleReaction(this.wheelFloor, 'like');
            }
          },
          onDislike: () => {
            if (this.wheelFloor !== null) {
              this.handleReaction(this.wheelFloor, 'dislike');
            }
          },
          onReport: () => {
            if (this.wheelFloor !== null) {
              this.openReportModal(this.wheelFloor);
            }
          },
          onReply: () => {
            const target: PostFloor | null = this.wheelFloor;
            this.wheelFloor = null;
            if (target !== null) {
              this.openReplyCompose(target);
            }
          },
          onReprint: () => {
            if (this.wheelFloor !== null) {
              this.openReprintModal(this.wheelFloor);
            }
          },
          onAddToCorpus: () => {
            if (this.wheelFloor !== null) {
              this.openCorpusModal(this.wheelFloor);
            }
          },
          onEdit: () => {
            const target: PostFloor | null = this.wheelFloor;
            this.wheelFloor = null;
            if (target !== null) {
              this.openEditCompose(target);
            }
          },
          onDelete: () => {
            const target: PostFloor | null = this.wheelFloor;
            this.wheelFloor = null;
            if (target !== null) {
              this.deleteTargetFloor = target;
            }
          },
          onDismiss: () => {
            this.wheelFloor = null;
          }
        })
      }

      // Layer 2: Option A Top-Right ··· Frosted-Glass Reading Tools Popover (#7)
      if (this.showToolsMenu) {
        Stack({ alignContent: Alignment.TopEnd }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#1A000000')
            .onClick(() => {
              this.showToolsMenu = false;
            })

          Column() {
            // 1. Offline Save
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                .fontSize(17)
                .fontColor([this.isSavedOffline ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
              Text($r('app.string.offline_save_btn'))
                .fontSize(14)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Text(this.isSavingOffline
                ? $r('app.string.offline_saving')
                : (this.isSavedOffline ? $r('app.string.offline_saved_btn') : $r('app.string.offline_not_saved')))
                .fontSize(11)
                .fontColor(this.isSavedOffline ? $r('sys.color.brand') : $r('sys.color.font_tertiary'))
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })
            .onClick(() => {
              this.showToolsMenu = false;
              this.toggleSaveOffline();
            })

            Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 14, right: 14 })

            // 2. Jump to Floor
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.list_number'))
                .fontSize(17)
                .fontColor([$r('sys.color.icon_primary')])
              Text($r('app.string.jump_floor_btn'))
                .fontSize(14)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Text(`${this.currentPage} / ${this.totalPages}`)
                .fontSize(11)
                .fontColor($r('sys.color.font_tertiary'))
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })
            .onClick(() => {
              this.showToolsMenu = false;
              this.jumpFloorInput = '';
              this.jumpPageInput = `${this.currentPage}`;
              this.showJumpModal = true;
            })

            Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 14, right: 14 })

            // 3. Monospace Font Toggle
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.textformat'))
                .fontSize(17)
                .fontColor([this.asciiMonospace ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
              Text($r('app.string.ascii_mono_btn'))
                .fontSize(14)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.asciiMonospace })
                .onChange((isOn: boolean) => {
                  this.asciiMonospace = isOn;
                })
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })

            Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: 14, right: 14 })

            // 4. Translate Thread Toggle
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.translate'))
                .fontSize(17)
                .fontColor([this.showTranslated ? $r('sys.color.brand') : $r('sys.color.icon_primary')])
              Text($r('app.string.thread_translate_btn'))
                .fontSize(14)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.showTranslated })
                .onChange((isOn: boolean) => {
                  if (isOn !== this.showTranslated) {
                    if (isOn && (!this.translationEnabled || !this.translationConfigured)) {
                      this.showToolsMenu = false;
                      this.showToast($r('app.string.thread_translate_not_ready'));
                      return;
                    }
                    this.toggleTranslation();
                  }
                })
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })
          }
          .width(232)
          .margin({ top: 52, right: 12 })
          .borderRadius(20)
          .backgroundColor($r('app.color.glass_dock_bg'))
          .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
          .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
        }
        .width('100%')
        .height('100%')
      }

      // Layer 2: Opaque Delete Confirmation Modal (#1)
      if (this.deleteTargetFloor !== null) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_MD }) {
            Text($r('app.string.floor_delete_confirm_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')
            Text($r('app.string.floor_delete_confirm_body'))
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .lineHeight(20)
              .width('100%')
            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.action_cancel'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  if (!this.isActionBusy) {
                    this.deleteTargetFloor = null;
                  }
                })
              Button(this.isActionBusy ? $r('app.string.floor_deleting') : $r('app.string.floor_action_delete'),
                { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .backgroundColor($r('sys.color.alert'))
                .fontColor($r('sys.color.font_on_primary'))
                .onClick(() => {
                  this.confirmDeleteFloor();
                })
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: 360 })
          .padding(DesignTokens.SPACE_LG)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('sys.color.comp_divider') })
          .borderRadius(DesignTokens.RADIUS_CARD)
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
          Blank()
        }
        .width('100%')
        .height('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor('#A6000000')
        .onClick(() => {
          if (!this.isActionBusy) {
            this.deleteTargetFloor = null;
          }
        })
      }

      // Layer 2: Opaque Report Modal
      if (this.reportTargetFloor !== null) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.report_modal_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            if (this.reportLoading) {
              Text($r('app.string.report_loading_categories'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .padding(DesignTokens.SPACE_SM)
            } else {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.reportCategories, (cat: ReportCategory) => {
                  Text(cat.label)
                    .fontSize(12)
                    .fontWeight(this.reportSelectedKey === cat.key ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.reportSelectedKey === cat.key
                      ? $r('sys.color.font_on_primary')
                      : $r('sys.color.font_primary'))
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .margin({ right: 8, bottom: 8 })
                    .backgroundColor(this.reportSelectedKey === cat.key
                      ? $r('sys.color.brand')
                      : $r('sys.color.comp_background_tertiary'))
                    .borderRadius(DesignTokens.RADIUS_CAPSULE)
                    .onClick(() => {
                      this.reportSelectedKey = cat.key;
                    })
                }, (cat: ReportCategory) => cat.key)
              }
              .width('100%')
            }

            TextArea({ text: this.reportNote, placeholder: $r('app.string.report_note_placeholder') })
              .width('100%')
              .height(84)
              .fontSize(13)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(12)
              .onChange((v: string) => {
                this.reportNote = v;
              })

            if (this.reportError !== '') {
              Text(this.reportError)
                .fontSize(12)
                .fontColor($r('sys.color.alert'))
                .width('100%')
            }

            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.action_cancel'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  if (!this.isActionBusy) {
                    this.reportTargetFloor = null;
                  }
                })
              Button(this.isActionBusy ? $r('app.string.action_submitting') : $r('app.string.report_submit_btn'),
                { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor(this.reportSelectedKey.length > 0 ? $r('sys.color.alert') : $r('sys.color.comp_background_tertiary'))
                .fontColor(this.reportSelectedKey.length > 0 ? $r('sys.color.font_on_primary') : $r('sys.color.font_tertiary'))
                .onClick(() => {
                  this.submitReport();
                })
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding(DesignTokens.SPACE_LG)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('sys.color.comp_divider') })
          .borderRadius(DesignTokens.RADIUS_CARD)
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
          Blank()
        }
        .width('100%')
        .height('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor('#A6000000')
        .onClick(() => {
          if (!this.isActionBusy) {
            this.reportTargetFloor = null;
          }
        })
      }

      // Layer 2: Opaque Reprint Modal
      if (this.reprintTargetFloor !== null) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.reprint_modal_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            TextInput({ text: this.reprintBoardInput, placeholder: $r('app.string.reprint_board_placeholder') })
              .width('100%')
              .height(44)
              .fontSize(14)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(12)
              .onChange((v: string) => {
                this.reprintBoardInput = v;
              })

            if (this.reprintError !== '') {
              Text(this.reprintError)
                .fontSize(12)
                .fontColor($r('sys.color.alert'))
                .width('100%')
            }

            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.action_cancel'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  if (!this.isActionBusy) {
                    this.reprintTargetFloor = null;
                  }
                })
              Button(this.isActionBusy ? $r('app.string.action_submitting') : $r('app.string.reprint_submit_btn'),
                { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor(this.reprintBoardInput.trim().length > 0 ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
                .fontColor(this.reprintBoardInput.trim().length > 0 ? $r('sys.color.font_on_primary') : $r('sys.color.font_tertiary'))
                .onClick(() => {
                  this.submitReprint();
                })
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding(DesignTokens.SPACE_LG)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('sys.color.comp_divider') })
          .borderRadius(DesignTokens.RADIUS_CARD)
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
          Blank()
        }
        .width('100%')
        .height('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor('#A6000000')
        .onClick(() => {
          if (!this.isActionBusy) {
            this.reprintTargetFloor = null;
          }
        })
      }

      // Layer 2: Opaque Add-to-Corpus Modal
      if (this.corpusTargetFloor !== null) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.corpus_modal_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            if (this.corpusLoading) {
              Text($r('app.string.corpus_loading'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .padding(DesignTokens.SPACE_SM)
            } else if (this.corpusEmpty) {
              Text($r('app.string.corpus_empty'))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(20)
                .width('100%')
            } else {
              Scroll() {
                Column({ space: 6 }) {
                  ForEach(this.corpusDirs, (d: CorpusDirectory) => {
                    Text(d.path)
                      .fontSize(13)
                      .fontWeight(this.corpusSelectedId === d.id ? FontWeight.Medium : FontWeight.Regular)
                      .fontColor(this.corpusSelectedId === d.id
                        ? $r('sys.color.font_on_primary')
                        : $r('sys.color.font_primary'))
                      .width('100%')
                      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                      .backgroundColor(this.corpusSelectedId === d.id
                        ? $r('sys.color.brand')
                        : $r('sys.color.comp_background_tertiary'))
                      .borderRadius(10)
                      .onClick(() => {
                        this.corpusSelectedId = d.id;
                      })
                  }, (d: CorpusDirectory) => d.id)
                }
                .width('100%')
              }
              .constraintSize({ maxHeight: 200 })
              .width('100%')
              .align(Alignment.Top)
            }

            if (this.corpusError !== '') {
              Text(this.corpusError)
                .fontSize(12)
                .fontColor($r('sys.color.alert'))
                .width('100%')
            }

            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.action_cancel'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  if (!this.isActionBusy) {
                    this.corpusTargetFloor = null;
                  }
                })
              if (!this.corpusEmpty) {
                Button(this.isActionBusy ? $r('app.string.action_submitting') : $r('app.string.corpus_submit_btn'),
                  { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .backgroundColor(this.corpusSelectedId.length > 0 ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
                  .fontColor(this.corpusSelectedId.length > 0 ? $r('sys.color.font_on_primary') : $r('sys.color.font_tertiary'))
                  .onClick(() => {
                    this.submitCorpus();
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding(DesignTokens.SPACE_LG)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('sys.color.comp_divider') })
          .borderRadius(DesignTokens.RADIUS_CARD)
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
          Blank()
        }
        .width('100%')
        .height('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor('#A6000000')
        .onClick(() => {
          if (!this.isActionBusy) {
            this.corpusTargetFloor = null;
          }
        })
      }

      // Layer 2: Opaque Jump-to-Floor Modal (M3.2)
      if (this.showJumpModal) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.jump_modal_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.jump_to_op'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.brand'))
                .onClick(() => {
                  this.showJumpModal = false;
                  this.listScroller.scrollToIndex(0, true, ScrollAlign.START);
                })
              Button($r('app.string.jump_to_bottom'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.brand'))
                .onClick(() => {
                  const items: DisplayFloorItem[] = this.displayItems();
                  this.showJumpModal = false;
                  if (items.length > 0) {
                    this.listScroller.scrollToIndex(items.length, true, ScrollAlign.END);
                  }
                })
            }
            .width('100%')

            Row({ space: DesignTokens.SPACE_SM }) {
              TextInput({ text: this.jumpFloorInput, placeholder: $r('app.string.jump_floor_placeholder') })
                .type(InputType.Number)
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
                .onChange((v: string) => {
                  this.jumpFloorInput = v;
                })
              Button($r('app.string.jump_go_btn'), { type: ButtonType.Capsule })
                .height(42)
                .fontSize(13)
                .backgroundColor($r('sys.color.brand'))
                .fontColor($r('sys.color.font_on_primary'))
                .onClick(() => {
                  const num: number = parseInt(this.jumpFloorInput.trim(), 10);
                  if (!isNaN(num) && num >= 0) {
                    this.showJumpModal = false;
                    this.jumpToFloorNumber(num);
                  }
                })
            }
            .width('100%')

            if (this.totalPages > 1) {
              Row({ space: DesignTokens.SPACE_SM }) {
                TextInput({ text: this.jumpPageInput, placeholder: $r('app.string.jump_page_placeholder') })
                  .type(InputType.Number)
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .borderRadius(12)
                  .onChange((v: string) => {
                    this.jumpPageInput = v;
                  })
                Button($r('app.string.jump_page_go_btn'), { type: ButtonType.Capsule })
                  .height(42)
                  .fontSize(13)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .fontColor($r('sys.color.brand'))
                  .onClick(() => {
                    const p: number = parseInt(this.jumpPageInput.trim(), 10);
                    if (!isNaN(p) && p >= 1 && p <= this.totalPages) {
                      this.showJumpModal = false;
                      this.loadPage(p, true, false);
                    }
                  })
              }
              .width('100%')
            }

            Button($r('app.string.action_cancel'), { type: ButtonType.Capsule })
              .width('100%')
              .height(40)
              .fontSize(14)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .fontColor($r('sys.color.font_primary'))
              .onClick(() => {
                this.showJumpModal = false;
              })
          }
          .width('100%')
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding(DesignTokens.SPACE_LG)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('sys.color.comp_divider') })
          .borderRadius(DesignTokens.RADIUS_CARD)
          .shadow({ radius: 24, color: '#4D000000', offsetX: 0, offsetY: 8 })
          .onClick(() => {})
          Blank()
        }
        .width('100%')
        .height('100%')
        .padding(DesignTokens.SPACE_MD)
        .backgroundColor('#A6000000')
        .onClick(() => {
          this.showJumpModal = false;
        })
      }

      // Layer 2: Full-screen lightbox overlay (does NOT release child-owned PixelMap!)
      if (this.lightboxPixelMap !== null) {
        Column() {
          // Top bar: filename + close button (click-absorbing so taps do not fall through)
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
              this.closeLightbox();
            })
          }
          .width('100%')
          .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: DesignTokens.SPACE_MD, bottom: DesignTokens.SPACE_SM })
          .onClick(() => {})

          // Center image stage: tapping backdrop/image dismisses the lightbox
          Column() {
            Image(this.lightboxPixelMap)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding(DesignTokens.SPACE_MD)
          .onClick(() => {
            this.closeLightbox();
          })

          // Bottom action bar: Share + compliant native SaveButton (never squeezed in top bar)
          if (this.lightboxHasBytes) {
            Row({ space: 16 }) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.share'))
                    .fontSize(16)
                    .fontColor([Color.White])
                  Text($r('app.string.image_share_btn'))
                    .fontSize(14)
                    .fontColor(Color.White)
                }
                .padding({ left: 16, right: 16 })
              }
              .height(40)
              .backgroundColor('#33FFFFFF')
              .accessibilityText($r('app.string.image_share_btn'))
              .onClick(() => {
                this.shareLightboxImage();
              })

              SaveButton({
                icon: SaveIconStyle.FULL_FILLED,
                text: SaveDescription.SAVE_IMAGE,
                buttonType: ButtonType.Capsule
              })
                .height(40)
                .fontSize(14)
                .iconSize(16)
                .fontColor(Color.White)
                .iconColor(Color.White)
                .backgroundColor($r('sys.color.brand'))
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .onClick((_event: ClickEvent, result: SaveButtonOnClickResult, error?: BusinessError<void>) => {
                  if (result === SaveButtonOnClickResult.SUCCESS) {
                    this.saveLightboxImageToGallery();
                  } else {
                    SafeLogger.warn(`SaveButton auth failed: result=${result}, code=${error?.code ?? 0}`);
                    this.showToast($r('app.string.image_save_failed'));
                  }
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ left: 20, right: 20, top: 12, bottom: 24 })
            .onClick(() => {})
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#F2000000')
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const w: number = Number(newArea.width);
      const h: number = Number(newArea.height);
      if (w > 0) {
        this.rootWidth = w;
      }
      if (h > 0) {
        this.rootHeight = h;
      }
      const gx: number = Number(newArea.globalPosition.x);
      const gy: number = Number(newArea.globalPosition.y);
      if (!isNaN(gx)) {
        this.rootWindowX = gx;
      }
      if (!isNaN(gy)) {
        this.rootWindowY = gy;
      }
    })
  }
}
