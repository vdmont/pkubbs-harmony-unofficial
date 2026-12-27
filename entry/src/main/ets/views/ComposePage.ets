import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BOARD_LOCALE_VERSION,
  APP_STORAGE_EFFECTIVE_LANG,
  APP_STORAGE_FONT_SCALE,
  AppError,
  AppErrorCode,
  AuthState,
  ComposeDraftRecord,
  FontScaleLevel,
  PublishPostResult,
  SafeLogger
} from '@pkubbs/common_core';
import { ComposeFormatUtil, TITLE_MAX_WIDTH } from '@pkubbs/bbs_datasource';
import { DesignTokens, UnofficialBanner } from '@pkubbs/common_ui';
import { ComposeRouteParam } from '../model/NavRouteParams';
import { AppServices } from '../services/AppServices';

@Component
export struct ComposePageView {
  @StorageProp(APP_STORAGE_FONT_SCALE) fontScale: FontScaleLevel = FontScaleLevel.DEFAULT;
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
    this.noReply = false;
    this.anonymous = false;
    this.submissionKey = ComposeFormatUtil.generateSubmissionKey();
    this.draftSavedHint = false;
    this.errorMessage = '';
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
          submissionKey: this.submissionKey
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
          submissionKey: this.submissionKey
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

            // Body TextArea card
            Column() {
              TextArea({ text: this.bodyText, placeholder: $r('app.string.compose_body_placeholder') })
                .width('100%')
                .constraintSize({ minHeight: 200 })
                .fontSize(DesignTokens.scaledFont(15, this.fontScale))
                .backgroundColor(Color.Transparent)
                .onChange((val: string) => {
                  this.bodyText = val;
                  this.persistDraft();
                })
            }
            .width('100%')
            .padding(DesignTokens.SPACE_SM)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(DesignTokens.RADIUS_CARD)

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
          .constraintSize({ maxWidth: DesignTokens.MAX_READ_WIDTH_VP })
          .padding(DesignTokens.SPACE_MD)
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_secondary'))

      // Explicit Preview & Confirm Modal Overlay (0 auto-retries on POST)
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
              Text(this.bodyText.trim())
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .lineHeight(20)
                .width('100%')
            }
            .constraintSize({ maxHeight: 200 })
            .width('100%')
            .align(Alignment.Top)
            .padding(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(12)

            Row({ space: 6 }) {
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
