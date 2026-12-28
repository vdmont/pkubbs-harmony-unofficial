import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  BreakpointHelper,
  BreakpointType,
  ComposeDraftRecord,
  FontScaleLevel,
  PublishPostResult,
  SafeLogger,
  UploadedMediaAttachment
} from '@pkubbs/common_core';
import {
  ComposeFormatUtil,
  InlineStyleSpan,
  MarkdownToBbsHtml,
  MAX_ATTACHMENTS_PER_POST,
  MAX_IMAGE_SIDE_PX,
  MAX_UPLOAD_BYTES,
  PKU_ANSI_COLORS_BRIGHT,
  PKU_ANSI_COLORS_PRIMARY,
  PreviewBlock,
  TITLE_MAX_WIDTH
} from '@pkubbs/bbs_datasource';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { ComposeRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';

function detectImageMime(bytes: ArrayBuffer): string {
  const view: Uint8Array = new Uint8Array(bytes);
  if (view.length >= 8 && view[0] === 137 && view[1] === 80 && view[2] === 78 && view[3] === 71 &&
    view[4] === 13 && view[5] === 10 && view[6] === 26 && view[7] === 10) {
    return 'image/png';
  }
  if (view.length >= 3 && view[0] === 255 && view[1] === 216 && view[2] === 255) {
    return 'image/jpeg';
  }
  if (view.length >= 6 && view[0] === 71 && view[1] === 73 && view[2] === 70 && view[3] === 56 &&
    (view[4] === 55 || view[4] === 57) && view[5] === 97) {
    return 'image/gif';
  }
  return '';
}

function extensionForMime(mime: string): string {
  if (mime === 'image/png') {
    return 'png';
  }
  if (mime === 'image/gif') {
    return 'gif';
  }
  return 'jpg';
}

function formatSizeShort(bytes: number): string {
  if (bytes < 1024) {
    return `${bytes} B`;
  }
  if (bytes < 1024 * 1024) {
    return `${(bytes / 1024).toFixed(1)} KB`;
  }
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

function spanDecorationType(span: InlineStyleSpan): TextDecorationType {
  if (span.underline) {
    return TextDecorationType.Underline;
  }
  if (span.strike) {
    return TextDecorationType.LineThrough;
  }
  return TextDecorationType.None;
}

@Component
export struct ComposePageView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
  @StorageProp(APP_STORAGE_BREAKPOINT) currentBreakpoint: BreakpointType = BreakpointType.SM;
  @StorageProp(APP_STORAGE_EFFECTIVE_LANG) effectiveLang: string = 'zh';
  @StorageProp(APP_STORAGE_BOARD_LOCALE_VERSION) boardLocaleVersion: number = 0;
  @Prop composeParam: ComposeRouteParam = {
    mode: 'new_topic',
    boardSlug: '',
    boardName: '',
    boardAnonymous: false,
    topicId: '',
    threadDetailPath: '',
    originalTitle: '',
    parentPostId: '',
    parentFloorNumber: -1,
    parentAuthor: '',
    parentSnippet: ''
  };
  @State titleText: string = '';
  @State bodyText: string = '';
  @State editorTab: number = 0;
  @State activeColorPicker: string = '';
  @State uploadedAttachments: UploadedMediaAttachment[] = [];
  @State isUploadingMedia: boolean = false;
  @State uploadStatusText: ResourceStr | string = '';
  @State quoteEnabled: boolean = true;
  @State notifyReplies: boolean = true;
  @State anonymous: boolean = false;
  @State noReply: boolean = false;
  @State showConfirmOverlay: boolean = false;
  @State isPublishing: boolean = false;
  @State draftSavedHint: boolean = false;
  @State errorMessage: ResourceStr | string = '';
  @State sessionExpired: boolean = false;
  private submissionKey: string = '';
  private draftKey: string = '';
  private publishedSuccessfully: boolean = false;
  onBack: () => void = () => {};
  onPublished: (location: string) => void = () => {};
  onRequireLogin: () => void = () => {};

  aboutToAppear(): void {
    this.draftKey = this.composeParam.mode === 'new_topic'
      ? `new:${this.composeParam.boardSlug}`
      : `reply:${this.composeParam.topicId}:${this.composeParam.parentPostId || 'root'}`;
    if (this.composeParam.mode === 'reply') {
      this.titleText = ComposeFormatUtil.formatReplyTitle(this.composeParam.originalTitle);
    }
    this.submissionKey = ComposeFormatUtil.generateSubmissionKey();
    this.restoreDraft();
  }

  aboutToDisappear(): void {
    if (!this.publishedSuccessfully && (this.titleText.trim().length > 0 || this.bodyText.trim().length > 0)) {
      this.persistDraft();
    }
  }

  private async restoreDraft(): Promise<void> {
    const draft: ComposeDraftRecord | null = await AppServices.draftsStore.getDraft(this.draftKey);
    if (draft !== null) {
      if (draft.title.length > 0) {
        this.titleText = draft.title;
      }
      if (draft.body.length > 0) {
        this.bodyText = draft.body;
      }
      if (draft.submissionKey.length > 0) {
        this.submissionKey = draft.submissionKey;
      }
      this.notifyReplies = draft.notifyReplies;
      this.anonymous = this.composeParam.boardAnonymous && draft.anonymous;
      this.noReply = draft.noReply;
      this.draftSavedHint = true;
    }
  }

  private persistDraft(): void {
    if (this.draftKey.length === 0) {
      return;
    }
    AppServices.draftsStore.saveDraft({
      draftKey: this.draftKey,
      title: this.titleText,
      body: this.bodyText,
      submissionKey: this.submissionKey,
      notifyReplies: this.notifyReplies,
      anonymous: this.anonymous,
      noReply: this.noReply,
      updatedAt: Date.now()
    });
    this.draftSavedHint = true;
  }

  private async clearDraft(): Promise<void> {
    await AppServices.draftsStore.deleteDraft(this.draftKey);
    this.titleText = this.composeParam.mode === 'reply'
      ? ComposeFormatUtil.formatReplyTitle(this.composeParam.originalTitle)
      : '';
    this.bodyText = '';
    this.editorTab = 0;
    this.activeColorPicker = '';
    this.noReply = false;
    this.anonymous = false;
    this.submissionKey = ComposeFormatUtil.generateSubmissionKey();
    this.draftSavedHint = false;
    this.errorMessage = '';
    this.uploadStatusText = '';
  }

  private appendSnippet(snippet: string): void {
    this.editorTab = 0;
    this.bodyText = `${this.bodyText}${snippet}`;
    this.persistDraft();
  }

  private insertColorToken(hex: string): void {
    if (this.activeColorPicker === 'fg') {
      this.appendSnippet(`[color=${hex}]text[/color]`);
    } else if (this.activeColorPicker === 'bg') {
      this.appendSnippet(`[bg=${hex}]text[/bg]`);
    }
    this.activeColorPicker = '';
  }

  private buildUploadTargetJson(): string {
    if (this.composeParam.mode === 'reply') {
      return JSON.stringify({
        'kind': 'reply',
        'topicId': this.composeParam.topicId
      });
    }
    return JSON.stringify({
      'kind': 'topic',
      'boardSlug': this.composeParam.boardSlug
    });
  }

  private readUriBytes(uri: string): ArrayBuffer {
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      if (stat.size <= 0) {
        return new ArrayBuffer(0);
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const readLen: number = fileIo.readSync(file.fd, buffer);
      if (readLen <= 0) {
        return new ArrayBuffer(0);
      }
      return readLen === stat.size ? buffer : buffer.slice(0, readLen);
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_closeErr) {
          // Ignore close error
        }
      }
    }
  }

  private async prepareImagePayload(rawBytes: ArrayBuffer): Promise<PreparedUploadPayload> {
    let mime: string = detectImageMime(rawBytes);
    let source: image.ImageSource | null = null;
    let pm: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      source = image.createImageSource(rawBytes);
      const info: image.ImageInfo = await source.getImageInfo();
      const origW: number = info.size.width;
      const origH: number = info.size.height;
      const needsResize: boolean = origW > MAX_IMAGE_SIDE_PX || origH > MAX_IMAGE_SIDE_PX;
      const needsConvert: boolean = mime.length === 0 || (rawBytes.byteLength > MAX_UPLOAD_BYTES && mime !== 'image/gif');
      if (!needsResize && !needsConvert && mime.length > 0 && rawBytes.byteLength <= MAX_UPLOAD_BYTES) {
        return { bytes: rawBytes, mime: mime };
      }
      const maxEdge: number = Math.max(origW, origH);
      const scale: number = maxEdge > MAX_IMAGE_SIDE_PX ? (MAX_IMAGE_SIDE_PX / maxEdge) : 1;
      const targetW: number = Math.max(1, Math.round(origW * scale));
      const targetH: number = Math.max(1, Math.round(origH * scale));
      pm = await source.createPixelMap({ desiredSize: { width: targetW, height: targetH } });
      packer = image.createImagePacker();
      const outMime: string = mime === 'image/png' && !needsConvert ? 'image/png' : 'image/jpeg';
      const packed: ArrayBuffer = await packer.packToData(pm, { format: outMime, quality: 90 });
      return { bytes: packed, mime: outMime };
    } finally {
      if (packer !== null) {
        packer.release();
      }
      if (pm !== null) {
        pm.release();
      }
      if (source !== null) {
        source.release();
      }
    }
  }

  private async pickAndUploadImages(): Promise<void> {
    if (this.isUploadingMedia) {
      return;
    }
    const remaining: number = MAX_ATTACHMENTS_PER_POST - this.uploadedAttachments.length;
    if (remaining <= 0) {
      this.errorMessage = $r('app.string.compose_upload_limit_reached');
      return;
    }
    this.errorMessage = '';
    this.sessionExpired = false;
    this.uploadStatusText = '';
    let uris: string[] = [];
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const opts: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opts.maxSelectNumber = Math.min(5, remaining);
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(opts);
      uris = result.photoUris;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`PhotoViewPicker failed: code=${bizErr.code}`);
      return;
    }
    if (uris.length === 0) {
      return;
    }
    this.isUploadingMedia = true;
    this.uploadStatusText = $r('app.string.compose_uploading_media');
    const targetJson: string = this.buildUploadTargetJson();
    try {
      for (let i = 0; i < uris.length; i++) {
        const raw: ArrayBuffer = this.readUriBytes(uris[i]);
        if (raw.byteLength === 0) {
          continue;
        }
        const prepared: PreparedUploadPayload = await this.prepareImagePayload(raw);
        if (prepared.bytes.byteLength > MAX_UPLOAD_BYTES) {
          this.errorMessage = $r('app.string.compose_upload_too_large');
          continue;
        }
        const filename: string = `image_${Date.now()}_${i + 1}.${extensionForMime(prepared.mime)}`;
        const uploaded: UploadedMediaAttachment = await AppServices.bbsRepository.uploadAttachment(
          targetJson,
          filename,
          prepared.mime,
          prepared.bytes
        );
        const nextList: UploadedMediaAttachment[] = [];
        for (let j = 0; j < this.uploadedAttachments.length; j++) {
          nextList.push(this.uploadedAttachments[j]);
        }
        nextList.push(uploaded);
        this.uploadedAttachments = nextList;
        if (uploaded.isImage && uploaded.url.length > 0) {
          const prefix: string = this.bodyText.length > 0 && !this.bodyText.endsWith('\n') ? '\n' : '';
          this.bodyText = `${this.bodyText}${prefix}![${uploaded.filename}](${uploaded.url})\n`;
          this.persistDraft();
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
        SafeLogger.warn(`Media upload failed: ${String(err)}`);
        this.errorMessage = err instanceof AppError ? err.message : $r('app.string.compose_upload_failed');
      }
    } finally {
      this.isUploadingMedia = false;
      this.uploadStatusText = '';
    }
  }

  private async removeAttachment(item: UploadedMediaAttachment): Promise<void> {
    const next: UploadedMediaAttachment[] = [];
    for (let i = 0; i < this.uploadedAttachments.length; i++) {
      if (this.uploadedAttachments[i].id !== item.id) {
        next.push(this.uploadedAttachments[i]);
      }
    }
    this.uploadedAttachments = next;
    if (item.temporary) {
      try {
        await AppServices.bbsRepository.deleteTemporaryAttachment(item.id);
      } catch (err) {
        SafeLogger.warn(`Temp attachment delete warning: ${String(err)}`);
      }
    }
  }

  private titleCharDisplayCount(): number {
    return Math.ceil(ComposeFormatUtil.computeTitleWidth(this.titleText) / 2);
  }

  private isTitleOverLimit(): boolean {
    return ComposeFormatUtil.computeTitleWidth(this.titleText) > TITLE_MAX_WIDTH;
  }

  private openPreviewConfirm(): void {
    this.errorMessage = '';
    this.sessionExpired = false;
    if (this.titleText.trim().length === 0) {
      this.errorMessage = $r('app.string.compose_err_empty_title');
      return;
    }
    if (this.isTitleOverLimit()) {
      this.errorMessage = $r('app.string.compose_err_title_too_long');
      return;
    }
    if (this.bodyText.trim().length === 0) {
      this.errorMessage = $r('app.string.compose_err_empty_body');
      return;
    }
    this.persistDraft();
    this.showConfirmOverlay = true;
  }

  private async submitOnce(): Promise<void> {
    if (this.isPublishing) {
      return;
    }
    this.isPublishing = true;
    this.errorMessage = '';
    this.sessionExpired = false;
    const mediaIds: number[] = [];
    for (let i = 0; i < this.uploadedAttachments.length; i++) {
      if (this.uploadedAttachments[i].temporary) {
        mediaIds.push(this.uploadedAttachments[i].id);
      }
    }
    try {
      let res: PublishPostResult;
      if (this.composeParam.mode === 'new_topic') {
        res = await AppServices.bbsRepository.createTopic({
          boardSlug: this.composeParam.boardSlug,
          title: this.titleText,
          plainBody: this.bodyText,
          notifyReplies: this.notifyReplies,
          anonymous: this.composeParam.boardAnonymous && this.anonymous,
          noReply: this.noReply,
          submissionKey: this.submissionKey,
          mediaIds: mediaIds
        });
      } else {
        res = await AppServices.bbsRepository.createReply({
          topicId: this.composeParam.topicId,
          title: this.titleText,
          plainBody: this.bodyText,
          parentPostId: this.composeParam.parentPostId,
          quoteEnabled: this.quoteEnabled && this.composeParam.parentPostId.length > 0,
          notifyReplies: this.notifyReplies,
          anonymous: this.composeParam.boardAnonymous && this.anonymous,
          submissionKey: this.submissionKey,
          mediaIds: mediaIds
        });
      }
      this.publishedSuccessfully = true;
      this.showConfirmOverlay = false;
      await AppServices.draftsStore.deleteDraft(this.draftKey);
      this.onPublished(res.location);
    } catch (err) {
      this.showConfirmOverlay = false;
      if (err instanceof AppError && err.code === AppErrorCode.SESSION_EXPIRED) {
        this.sessionExpired = true;
        this.errorMessage = $r('app.string.error_session_expired');
        AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AuthState.EXPIRED);
      } else if (err instanceof AppError && err.code === AppErrorCode.RATE_LIMITED) {
        this.errorMessage = $r('app.string.error_rate_limited');
      } else {
        SafeLogger.warn(`Compose publish failed: ${String(err)}`);
        this.errorMessage = err instanceof AppError ? err.message : $r('app.string.error_load_failed');
      }
    } finally {
      this.isPublishing = false;
    }
  }

  @Builder
  private ToolbarChip(label: ResourceStr | string, active: boolean, handler: () => void) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(active ? $r('sys.color.font_on_primary') : $r('sys.color.font_primary'))
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .margin({ right: 6 })
      .backgroundColor(active ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
      .borderRadius(8)
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        handler();
      })
  }

  @Builder
  private InlineSpansText(spans: InlineStyleSpan[], baseSize: number) {
    Text() {
      ForEach(spans, (s: InlineStyleSpan) => {
        Span(s.text)
          .fontSize(DesignTokens.scaledFont(s.code || s.math ? Math.max(11, baseSize - 1) : baseSize, this.fontScale))
          .fontWeight(s.bold ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(s.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontFamily(s.code || s.math ? 'monospace' : 'sans-serif')
          .fontColor(s.color.length > 0
            ? s.color
            : ((s.linkUrl.length > 0 || s.math) ? $r('sys.color.brand') : $r('sys.color.font_primary')))
          .decoration({
            type: s.linkUrl.length > 0 ? TextDecorationType.Underline : spanDecorationType(s)
          })
          .textBackgroundStyle({
            color: s.bgColor.length > 0 ? s.bgColor : Color.Transparent
          })
      })
    }
    .lineHeight(DesignTokens.scaledFont(baseSize + 8, this.fontScale))
    .width('100%')
  }

  @Builder
  private RichPreviewContent(blocks: PreviewBlock[]) {
    Column({ space: 6 }) {
      ForEach(blocks, (b: PreviewBlock, idx: number) => {
        if (b.kind === 'blank') {
          Column().height(6)
        } else if (b.kind === 'code_block') {
          Column({ space: 4 }) {
            if (b.codeLang.length > 0) {
              Text(b.codeLang)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
            }
            Text(b.rawText)
              .fontSize(DesignTokens.scaledFont(12, this.fontScale))
              .fontFamily('monospace')
              .fontColor($r('sys.color.font_primary'))
              .lineHeight(DesignTokens.scaledFont(18, this.fontScale))
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(10)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(10)
        } else if (b.kind === 'math_block') {
          Column({ space: 4 }) {
            Text('TeX')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.brand'))
            Text(b.rawText)
              .fontSize(DesignTokens.scaledFont(13, this.fontScale))
              .fontFamily('monospace')
              .fontColor($r('sys.color.font_primary'))
              .textAlign(TextAlign.Center)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(10)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .border({ width: { left: 3 }, color: $r('sys.color.brand') })
          .borderRadius({ topRight: 10, bottomRight: 10, topLeft: 2, bottomLeft: 2 })
        } else if (b.kind === 'blockquote') {
          Column({ space: 3 }) {
            ForEach(b.quoteLines, (ql: InlineStyleSpan[]) => {
              this.InlineSpansText(ql, 13)
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .border({ width: { left: 3 }, color: $r('sys.color.brand') })
          .borderRadius({ topRight: 8, bottomRight: 8, topLeft: 2, bottomLeft: 2 })
        } else if (b.kind === 'image') {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.picture'))
              .fontSize(15)
              .fontColor([$r('sys.color.brand')])
            Text(b.imageAlt.length > 0 ? b.imageAlt : b.imageUrl)
              .fontSize(12)
              .fontColor($r('sys.color.brand'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(10)
        } else {
          this.InlineSpansText(b.spans, 14)
        }
      }, (_b: PreviewBlock, idx: number) => `${idx}_${this.bodyText.length}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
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
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_back'))
          .keyboardShortcut(FunctionKey.ESC, [], () => {
            if (this.showConfirmOverlay) {
              if (!this.isPublishing) {
                this.showConfirmOverlay = false;
              }
            } else {
              this.onBack();
            }
          })
          .onClick(() => {
            this.onBack();
          })

          Text(this.composeParam.mode === 'new_topic'
            ? $r('app.string.compose_title_new')
            : $r('app.string.compose_title_reply'))
            .fontSize(DesignTokens.scaledFont(17, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)

          Button($r('app.string.compose_preview_btn'), { type: ButtonType.Capsule })
            .height(36)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .backgroundColor($r('sys.color.brand'))
            .fontColor($r('sys.color.font_on_primary'))
            .hoverEffect(HoverEffect.Highlight)
            .onClick(() => {
              this.openPreviewConfirm();
            })
        }
        .width('100%')
        .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD, top: 8, bottom: 8 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .border({ width: { bottom: 0.5 }, color: $r('sys.color.comp_divider') })

        Scroll() {
          Column({ space: DesignTokens.CARD_GAP }) {
            // Board / Draft status row
            Row({ space: DesignTokens.SPACE_SM }) {
              Text(AppServices.boardLocaleService.localizeBoard(
                this.composeParam.boardSlug,
                this.composeParam.boardName,
                this.effectiveLang
              ))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .borderRadius(DesignTokens.RADIUS_CAPSULE)

              if (this.draftSavedHint) {
                Text($r('app.string.compose_draft_saved'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_tertiary'))
              }
              Blank()
              if (this.draftSavedHint || this.bodyText.length > 0) {
                Text($r('app.string.compose_draft_clear'))
                  .fontSize(12)
                  .fontColor($r('sys.color.alert'))
                  .onClick(() => {
                    this.clearDraft();
                  })
              }
            }
            .width('100%')

            // Error banner (draft stays 100% preserved)
            if (this.errorMessage !== '') {
              Column({ space: DesignTokens.SPACE_SM }) {
                Text(this.errorMessage)
                  .fontSize(13)
                  .fontColor($r('sys.color.alert'))
                  .width('100%')
                if (this.sessionExpired) {
                  Button($r('app.string.action_relogin'), { type: ButtonType.Capsule })
                    .height(36)
                    .fontSize(13)
                    .backgroundColor($r('sys.color.brand'))
                    .fontColor($r('sys.color.font_on_primary'))
                    .onClick(() => {
                      this.persistDraft();
                      this.onRequireLogin();
                    })
                }
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }

            // Optional quoted floor preview when replying to a specific post
            if (this.composeParam.mode === 'reply' && this.composeParam.parentPostId.length > 0) {
              Column({ space: DesignTokens.SPACE_XS }) {
                Row({ space: DesignTokens.SPACE_SM }) {
                  Text($r('app.string.compose_quote_toggle'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.font_primary'))
                    .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.quoteEnabled })
                    .onChange((isOn: boolean) => {
                      this.quoteEnabled = isOn;
                    })
                }
                .width('100%')

                if (this.quoteEnabled) {
                  Column({ space: 2 }) {
                    Row({ space: 4 }) {
                      Text(`${this.composeParam.parentFloorNumber}`)
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.brand'))
                      Text($r('app.string.thread_floor_suffix'))
                        .fontSize(11)
                        .fontColor($r('sys.color.brand'))
                      if (this.composeParam.parentAuthor.length > 0) {
                        Text(`· ${this.composeParam.parentAuthor}`)
                          .fontSize(11)
                          .fontColor($r('sys.color.font_secondary'))
                      }
                    }
                    if (this.composeParam.parentSnippet.length > 0) {
                      Text(this.composeParam.parentSnippet)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                        .maxLines(3)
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
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }

            // Title input card with live byte-width counter
            Column({ space: 6 }) {
              Row({ space: DesignTokens.SPACE_SM }) {
                Text($r('app.string.compose_title_label'))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_secondary'))
                  .layoutWeight(1)
                Row({ space: 0 }) {
                  Text(`${this.titleCharDisplayCount()}`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.isTitleOverLimit() ? $r('sys.color.alert') : $r('sys.color.font_secondary'))
                  Text($r('app.string.compose_title_limit_suffix'))
                    .fontSize(11)
                    .fontColor(this.isTitleOverLimit() ? $r('sys.color.alert') : $r('sys.color.font_tertiary'))
                }
              }
              .width('100%')

              TextInput({ text: this.titleText, placeholder: $r('app.string.compose_title_placeholder') })
                .width('100%')
                .height(42)
                .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(12)
                .onChange((val: string) => {
                  this.titleText = val;
                  this.persistDraft();
                })

              if (this.isTitleOverLimit()) {
                Text($r('app.string.compose_title_too_long'))
                  .fontSize(11)
                  .fontColor($r('sys.color.alert'))
                  .width('100%')
              }
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)

            // Rich Markdown Body Card: Edit/Preview tabs + formatting toolbar + 16-color palette
            Column({ space: DesignTokens.SPACE_SM }) {
              Row({ space: 4 }) {
                Text($r('app.string.compose_tab_edit'))
                  .layoutWeight(1)
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(this.editorTab === 0 ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.editorTab === 0 ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
                  .backgroundColor(this.editorTab === 0 ? $r('sys.color.comp_background_list_card') : Color.Transparent)
                  .borderRadius(DesignTokens.RADIUS_CAPSULE)
                  .onClick(() => {
                    this.editorTab = 0;
                  })

                Text($r('app.string.compose_tab_preview'))
                  .layoutWeight(1)
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(this.editorTab === 1 ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.editorTab === 1 ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
                  .backgroundColor(this.editorTab === 1 ? $r('sys.color.comp_background_list_card') : Color.Transparent)
                  .borderRadius(DesignTokens.RADIUS_CAPSULE)
                  .onClick(() => {
                    this.editorTab = 1;
                    this.activeColorPicker = '';
                  })
              }
              .width('100%')
              .padding(3)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(DesignTokens.RADIUS_CAPSULE)

              Scroll() {
                Row() {
                  this.ToolbarChip($r('app.string.compose_fmt_bold'), false, () => { this.appendSnippet('**bold**'); })
                  this.ToolbarChip($r('app.string.compose_fmt_italic'), false, () => { this.appendSnippet('*italic*'); })
                  this.ToolbarChip($r('app.string.compose_fmt_underline'), false, () => { this.appendSnippet('++underline++'); })
                  this.ToolbarChip($r('app.string.compose_fmt_strike'), false, () => { this.appendSnippet('~~strike~~'); })
                  this.ToolbarChip($r('app.string.compose_fmt_color'), this.activeColorPicker === 'fg', () => {
                    this.activeColorPicker = this.activeColorPicker === 'fg' ? '' : 'fg';
                  })
                  this.ToolbarChip($r('app.string.compose_fmt_bg'), this.activeColorPicker === 'bg', () => {
                    this.activeColorPicker = this.activeColorPicker === 'bg' ? '' : 'bg';
                  })
                  this.ToolbarChip($r('app.string.compose_fmt_quote'), false, () => { this.appendSnippet('\n> quote'); })
                  this.ToolbarChip($r('app.string.compose_fmt_code'), false, () => { this.appendSnippet('\n```\ncode\n```\n'); })
                  this.ToolbarChip($r('app.string.compose_fmt_math'), false, () => { this.appendSnippet('$x^2$'); })
                  this.ToolbarChip($r('app.string.compose_fmt_tex'), false, () => { this.appendSnippet('\n$$\n\\sum_{i=1}^n i\n$$\n'); })
                  this.ToolbarChip($r('app.string.compose_fmt_link'), false, () => { this.appendSnippet('[link](https://)'); })
                  this.ToolbarChip($r('app.string.compose_fmt_image'), this.isUploadingMedia, () => { this.pickAndUploadImages(); })
                }
                .padding({ top: 2, bottom: 2 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')

              if (this.activeColorPicker.length > 0) {
                Column({ space: 6 }) {
                  Text(this.activeColorPicker === 'fg'
                    ? $r('app.string.compose_color_fg_title')
                    : $r('app.string.compose_color_bg_title'))
                    .fontSize(11)
                    .fontColor($r('sys.color.font_secondary'))
                    .width('100%')

                  Row({ space: 6 }) {
                    ForEach(PKU_ANSI_COLORS_PRIMARY, (hex: string) => {
                      Column()
                        .layoutWeight(1)
                        .height(26)
                        .backgroundColor(hex)
                        .border({ width: 0.5, color: $r('sys.color.comp_divider') })
                        .borderRadius(6)
                        .onClick(() => {
                          this.insertColorToken(hex);
                        })
                    }, (hex: string) => `p_${hex}`)
                  }
                  .width('100%')

                  Row({ space: 6 }) {
                    ForEach(PKU_ANSI_COLORS_BRIGHT, (hex: string) => {
                      Column()
                        .layoutWeight(1)
                        .height(26)
                        .backgroundColor(hex)
                        .border({ width: 0.5, color: $r('sys.color.comp_divider') })
                        .borderRadius(6)
                        .onClick(() => {
                          this.insertColorToken(hex);
                        })
                    }, (hex: string) => `b_${hex}`)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(8)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(10)
              }

              if (this.uploadStatusText !== '') {
                Text(this.uploadStatusText)
                  .fontSize(11)
                  .fontColor($r('sys.color.brand'))
                  .width('100%')
              }

              if (this.editorTab === 0) {
                TextArea({ text: this.bodyText, placeholder: $r('app.string.compose_body_placeholder') })
                  .width('100%')
                  .constraintSize({ minHeight: 200 })
                  .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                  .backgroundColor(Color.Transparent)
                  .onChange((val: string) => {
                    this.bodyText = val;
                    this.persistDraft();
                  })
              } else {
                Column() {
                  if (this.bodyText.trim().length === 0) {
                    Text($r('app.string.compose_preview_empty'))
                      .fontSize(13)
                      .fontColor($r('sys.color.font_tertiary'))
                      .padding(DesignTokens.SPACE_MD)
                  } else {
                    this.RichPreviewContent(MarkdownToBbsHtml.parseBlocks(this.bodyText))
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: 200 })
                .padding(DesignTokens.SPACE_XS)
                .alignItems(HorizontalAlign.Start)
              }
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)

            // Uploaded Media Attachments list
            if (this.uploadedAttachments.length > 0) {
              Column({ space: 6 }) {
                Row({ space: 4 }) {
                  Text($r('app.string.compose_attachments_title'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.font_secondary'))
                    .layoutWeight(1)
                  Text(`${this.uploadedAttachments.length}/${MAX_ATTACHMENTS_PER_POST}`)
                    .fontSize(11)
                    .fontColor($r('sys.color.font_tertiary'))
                }
                .width('100%')

                ForEach(this.uploadedAttachments, (att: UploadedMediaAttachment) => {
                  Row({ space: DesignTokens.SPACE_SM }) {
                    SymbolGlyph($r('sys.symbol.picture'))
                      .fontSize(16)
                      .fontColor([$r('sys.color.brand')])
                    Column({ space: 2 }) {
                      Text(att.filename)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                      Text(formatSizeShort(att.sizeBytes))
                        .fontSize(10)
                        .fontColor($r('sys.color.font_tertiary'))
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (att.isImage && att.url.length > 0) {
                      Text($r('app.string.compose_attachment_insert'))
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.brand'))
                        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .borderRadius(DesignTokens.RADIUS_CAPSULE)
                        .onClick(() => {
                          this.appendSnippet(`\n![${att.filename}](${att.url})\n`);
                        })
                    }

                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.xmark'))
                        .fontSize(13)
                        .fontColor([$r('sys.color.alert')])
                    }
                    .width(28)
                    .height(28)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .accessibilityText($r('app.string.compose_attachment_remove'))
                    .onClick(() => {
                      this.removeAttachment(att);
                    })
                  }
                  .width('100%')
                  .padding({ left: 10, right: 8, top: 8, bottom: 8 })
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .borderRadius(10)
                }, (att: UploadedMediaAttachment) => `${att.id}`)
              }
              .width('100%')
              .padding(DesignTokens.SPACE_MD)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(DesignTokens.RADIUS_CARD)
            }

            // Options card
            Column() {
              Row({ space: DesignTokens.SPACE_SM }) {
                Text($r('app.string.compose_notify_label'))
                  .fontSize(DesignTokens.scaledFont(14, this.fontScale))
                  .fontColor(this.anonymous ? $r('sys.color.font_tertiary') : $r('sys.color.font_primary'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.anonymous ? false : this.notifyReplies })
                  .onChange((isOn: boolean) => {
                    if (!this.anonymous) {
                      this.notifyReplies = isOn;
                      this.persistDraft();
                    }
                  })
              }
              .width('100%')
              .height(50)
              .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })

              if (this.composeParam.mode === 'new_topic') {
                Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                Row({ space: DesignTokens.SPACE_SM }) {
                  Text($r('app.string.compose_noreply_label'))
                    .fontSize(DesignTokens.scaledFont(14, this.fontScale))
                    .fontColor($r('sys.color.font_primary'))
                    .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.noReply })
                    .onChange((isOn: boolean) => {
                      this.noReply = isOn;
                      this.persistDraft();
                    })
                }
                .width('100%')
                .height(50)
                .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
              }

              if (this.composeParam.boardAnonymous) {
                Divider().color($r('sys.color.comp_divider')).strokeWidth(0.5).margin({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
                Row({ space: DesignTokens.SPACE_SM }) {
                  Text($r('app.string.compose_anonymous_label'))
                    .fontSize(DesignTokens.scaledFont(14, this.fontScale))
                    .fontColor($r('sys.color.font_primary'))
                    .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.anonymous })
                    .onChange((isOn: boolean) => {
                      this.anonymous = isOn;
                      this.persistDraft();
                    })
                }
                .width('100%')
                .height(50)
                .padding({ left: DesignTokens.SPACE_MD, right: DesignTokens.SPACE_MD })
              }
            }
            .width('100%')
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)

            // PKU BBS rules reminder card
            Column({ space: 4 }) {
              Text($r('app.string.compose_rules_title'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.warning'))
                .width('100%')
              Text($r('app.string.compose_rules_body'))
                .fontSize(11)
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(17)
                .width('100%')
            }
            .width('100%')
            .padding(DesignTokens.SPACE_MD)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)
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

      // Explicit Preview & Confirm Modal Overlay (opaque surface, 0 auto-retries on POST)
      if (this.showConfirmOverlay) {
        Column() {
          Blank()
          Column({ space: DesignTokens.SPACE_SM }) {
            Text($r('app.string.compose_confirm_title'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            Text(this.titleText.trim())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')

            Scroll() {
              this.RichPreviewContent(MarkdownToBbsHtml.parseBlocks(this.bodyText.trim()))
            }
            .constraintSize({ maxHeight: 220 })
            .width('100%')
            .align(Alignment.Top)
            .padding(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(12)

            Row({ space: 6 }) {
              if (this.uploadedAttachments.length > 0) {
                Text($r('app.string.compose_confirm_attachments_prefix'))
                  .fontSize(11)
                  .fontColor($r('sys.color.brand'))
                Text(`${this.uploadedAttachments.length}`)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.brand'))
              }
              if (this.composeParam.boardAnonymous && this.anonymous) {
                Text($r('app.string.compose_opt_anonymous'))
                  .fontSize(11)
                  .fontColor($r('sys.color.brand'))
              }
              if (this.composeParam.mode === 'new_topic' && this.noReply) {
                Text($r('app.string.compose_opt_noreply'))
                  .fontSize(11)
                  .fontColor($r('sys.color.brand'))
              }
              if (!this.anonymous && this.notifyReplies) {
                Text($r('app.string.compose_opt_notify'))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
              }
            }
            .width('100%')

            Text($r('app.string.compose_confirm_warning'))
              .fontSize(11)
              .fontColor($r('sys.color.warning'))
              .lineHeight(16)
              .width('100%')

            Row({ space: DesignTokens.SPACE_SM }) {
              Button($r('app.string.compose_confirm_back'), { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .onClick(() => {
                  if (!this.isPublishing) {
                    this.showConfirmOverlay = false;
                  }
                })

              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.paperplane_fill'))
                    .fontSize(15)
                    .fontColor([$r('sys.color.font_on_primary')])
                  Text(this.isPublishing ? $r('app.string.compose_publishing') : $r('app.string.compose_confirm_submit'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.font_on_primary'))
                }
              }
              .layoutWeight(1)
              .height(44)
              .backgroundColor($r('sys.color.brand'))
              .onClick(() => {
                this.submitOnce();
              })
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: BreakpointHelper.maxReadWidthVp(this.currentBreakpoint) })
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
          if (!this.isPublishing) {
            this.showConfirmOverlay = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

interface PreparedUploadPayload {
  bytes: ArrayBuffer;
  mime: string;
}
