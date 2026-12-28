import { PostFloor } from '@pkubbs/common_core';
import { DesignTokens, GlassSurfaceHelper } from '@pkubbs/common_ui';

const WHEEL_DIAMETER: number = 228;
const WHEEL_RADIUS: number = 114;
const HUB_RADIUS: number = 24;

/**
 * HarmonyOS 7.0 Fluid Glass 6-Sector Radial Floor Action Wheel.
 * Anchored where the user tapped (clamped gently inside viewport bounds to avoid clipping).
 * Transparent icons sit directly inside each pie sector — zero nested circular button badges.
 *
 * Polar layout (icon radius = 74vp around center 24vp hub):
 *   -120 deg (Top-Left):     Like
 *    -60 deg (Top-Right):    Dislike
 *      0 deg (Right):        Report
 *     60 deg (Bottom-Right): Reply
 *    120 deg (Bottom-Left):  Reprint
 *    180 deg (Left):         Add to Corpus
 */
@Component
export struct FloorActionWheelOverlay {
  @Prop floor: PostFloor = {
    postId: '',
    floorNumber: 0,
    author: '',
    avatarUrl: '',
    isOp: false,
    timestamp: '',
    ipRegion: '',
    bodyText: '',
    quotedText: '',
    parentPostId: '',
    rootPostId: '',
    likes: 0,
    dislikes: 0,
    imageUrls: [],
    attachments: []
  };
  @Prop canReply: boolean = true;
  @Prop canEdit: boolean = false;
  @Prop canDelete: boolean = false;
  @Prop busy: boolean = false;
  @Prop anchorX: number = 0;
  @Prop anchorY: number = 0;
  @Prop containerWidth: number = 360;
  @Prop containerHeight: number = 780;
  private dividerSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private dividerCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.dividerSettings);

  onLike: () => void = () => {};
  onDislike: () => void = () => {};
  onReport: () => void = () => {};
  onReply: () => void = () => {};
  onReprint: () => void = () => {};
  onAddToCorpus: () => void = () => {};
  onEdit: () => void = () => {};
  onDelete: () => void = () => {};
  onDismiss: () => void = () => {};

  private centerX(): number {
    const minX: number = WHEEL_RADIUS + 12;
    const maxX: number = Math.max(minX, this.containerWidth - WHEEL_RADIUS - 12);
    const raw: number = this.anchorX > 0 ? this.anchorX : this.containerWidth / 2;
    if (raw < minX) {
      return minX;
    }
    if (raw > maxX) {
      return maxX;
    }
    return raw;
  }

  private centerY(): number {
    const minY: number = WHEEL_RADIUS + 56;
    const maxY: number = Math.max(minY, this.containerHeight - WHEEL_RADIUS - 28);
    const raw: number = this.anchorY > 0 ? this.anchorY : this.containerHeight / 2;
    if (raw < minY) {
      return minY;
    }
    if (raw > maxY) {
      return maxY;
    }
    return raw;
  }

  private pillY(): number {
    const cy: number = this.centerY();
    const aboveY: number = cy - WHEEL_RADIUS - 40;
    if (aboveY >= 46) {
      return aboveY;
    }
    return Math.min(this.containerHeight - 40, cy + WHEEL_RADIUS + 10);
  }

  private authorBarY(): number {
    const cy: number = this.centerY();
    const belowY: number = cy + WHEEL_RADIUS + 12;
    if (belowY + 40 <= this.containerHeight - 16) {
      return belowY;
    }
    return Math.max(46, cy - WHEEL_RADIUS - 82);
  }

  private drawDividers(): void {
    const ctx: CanvasRenderingContext2D = this.dividerCtx;
    ctx.clearRect(0, 0, WHEEL_DIAMETER, WHEEL_DIAMETER);
    ctx.strokeStyle = 'rgba(160, 170, 188, 0.34)';
    ctx.lineWidth = 0.8;

    // Inner hub ring
    ctx.beginPath();
    ctx.arc(WHEEL_RADIUS, WHEEL_RADIUS, HUB_RADIUS, 0, Math.PI * 2);
    ctx.stroke();

    // 6 radial sector divider lines at 30°, 90°, 150°, 210°, 270°, 330°
    const anglesDeg: number[] = [30, 90, 150, 210, 270, 330];
    for (let i = 0; i < anglesDeg.length; i++) {
      const rad: number = anglesDeg[i] * Math.PI / 180;
      const x1: number = WHEEL_RADIUS + Math.cos(rad) * HUB_RADIUS;
      const y1: number = WHEEL_RADIUS + Math.sin(rad) * HUB_RADIUS;
      const x2: number = WHEEL_RADIUS + Math.cos(rad) * WHEEL_RADIUS;
      const y2: number = WHEEL_RADIUS + Math.sin(rad) * WHEEL_RADIUS;
      ctx.beginPath();
      ctx.moveTo(x1, y1);
      ctx.lineTo(x2, y2);
      ctx.stroke();
    }
  }

  @Builder
  private SectorActionNode(
    label: Resource,
    icon: Resource,
    tintColor: ResourceColor,
    posX: number,
    posY: number,
    enabled: boolean,
    action: () => void
  ) {
    Column({ space: 3 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([enabled ? tintColor : $r('sys.color.font_tertiary')])

      Text(label)
        .fontSize(10.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(enabled ? tintColor : $r('sys.color.font_tertiary'))
        .maxLines(1)
    }
    .width(62)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(Color.Transparent)
    .position({ x: posX - 31, y: posY - 26 })
    .opacity(enabled ? 1.0 : 0.42)
    .accessibilityText(label)
    .onClick(() => {
      if (enabled && !this.busy) {
        action();
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Compact Fluid Glass floor context pill anchored cleanly beside the wheel
      Row({ space: 6 }) {
        if (this.floor.floorNumber === 0) {
          Text($r('app.string.thread_floor_op_main'))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.brand'))
        } else {
          Row({ space: 1 }) {
            Text(`${this.floor.floorNumber}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.brand'))
            Text($r('app.string.thread_floor_suffix'))
              .fontSize(11)
              .fontColor($r('sys.color.brand'))
          }
        }
        Text('·')
          .fontSize(11)
          .fontColor($r('sys.color.font_tertiary'))
        Text(this.floor.author.length > 0 ? this.floor.author : $r('app.string.thread_anonymous_author'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .height(30)
      .constraintSize({ maxWidth: 200 })
      .padding({ left: 12, right: 12 })
      .borderRadius(DesignTokens.RADIUS_CAPSULE)
      .backgroundColor($r('app.color.glass_wheel_bg'))
      .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
      .shadow({ radius: 14, color: '#33000000', offsetX: 0, offsetY: 4 })
      .position({ x: this.centerX() - 72, y: this.pillY() })
      .onClick(() => {})

      // Tap-anchored 228x228 Fluid Glass Pie-Sector Wheel
      Stack({ alignContent: Alignment.Center }) {
        // Hairline transparent radial dividers between the 6 pie sectors
        Canvas(this.dividerCtx)
          .width(WHEEL_DIAMETER)
          .height(WHEEL_DIAMETER)
          .hitTestBehavior(HitTestMode.None)
          .onReady(() => {
            this.drawDividers();
          })

        // Like (Top-Left: -120° -> x=77, y=50)
        this.SectorActionNode(
          $r('app.string.floor_action_like'),
          this.floor.userReaction === 'like' ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
          this.floor.userReaction === 'like' ? $r('sys.color.brand') : $r('sys.color.font_primary'),
          77,
          50,
          this.floor.canReact !== false,
          () => {
            this.onLike();
          }
        )

        // Dislike (Top-Right: -60° -> x=151, y=50)
        this.SectorActionNode(
          $r('app.string.floor_action_dislike'),
          this.floor.userReaction === 'dislike' ? $r('sys.symbol.hand_thumbsdown_fill') : $r('sys.symbol.hand_thumbsdown'),
          this.floor.userReaction === 'dislike' ? $r('sys.color.alert') : $r('sys.color.font_primary'),
          151,
          50,
          this.floor.canReact !== false,
          () => {
            this.onDislike();
          }
        )

        // Report (Right: 0° -> x=188, y=114)
        this.SectorActionNode(
          $r('app.string.floor_action_report'),
          $r('sys.symbol.flag'),
          $r('sys.color.warning'),
          188,
          114,
          true,
          () => {
            this.onReport();
          }
        )

        // Reply (Bottom-Right: 60° -> x=151, y=178)
        this.SectorActionNode(
          $r('app.string.floor_action_reply'),
          $r('sys.symbol.arrowshape_turn_up_left'),
          $r('sys.color.brand'),
          151,
          178,
          this.canReply,
          () => {
            this.onReply();
          }
        )

        // Reprint (Bottom-Left: 120° -> x=77, y=178)
        this.SectorActionNode(
          $r('app.string.floor_action_reprint'),
          $r('sys.symbol.arrowshape_turn_up_right'),
          $r('sys.color.font_primary'),
          77,
          178,
          true,
          () => {
            this.onReprint();
          }
        )

        // Add to Corpus (Left: 180° -> x=40, y=114)
        this.SectorActionNode(
          $r('app.string.floor_action_corpus'),
          $r('sys.symbol.folder_badge_plus'),
          $r('sys.color.font_primary'),
          40,
          114,
          true,
          () => {
            this.onAddToCorpus();
          }
        )

        // Central transparent X close hub
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(17)
            .fontColor([$r('sys.color.font_primary')])
        }
        .width(HUB_RADIUS * 2)
        .height(HUB_RADIUS * 2)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.floor_action_close'))
        .onClick(() => {
          this.onDismiss();
        })
      }
      .width(WHEEL_DIAMETER)
      .height(WHEEL_DIAMETER)
      .borderRadius(WHEEL_RADIUS)
      .backgroundColor($r('app.color.glass_wheel_bg'))
      .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
      .shadow({ radius: 32, color: '#59000000', offsetX: 0, offsetY: 10 })
      .position({ x: this.centerX() - WHEEL_RADIUS, y: this.centerY() - WHEEL_RADIUS })
      .onClick(() => {})

      // Author-only Frosted Glass Edit / Delete capsule bar
      if (this.canEdit || this.canDelete) {
        Row({ space: 10 }) {
          if (this.canEdit) {
            Row({ space: 5 }) {
              SymbolGlyph($r('sys.symbol.square_and_pencil'))
                .fontSize(15)
                .fontColor([$r('sys.color.brand')])
              Text($r('app.string.floor_action_edit'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .onClick(() => {
              if (!this.busy) {
                this.onEdit();
              }
            })
          }
          if (this.canEdit && this.canDelete) {
            Column()
              .width(0.5)
              .height(16)
              .backgroundColor($r('sys.color.comp_divider'))
          }
          if (this.canDelete) {
            Row({ space: 5 }) {
              SymbolGlyph($r('sys.symbol.trash'))
                .fontSize(15)
                .fontColor([$r('sys.color.alert')])
              Text($r('app.string.floor_action_delete'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.alert'))
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .onClick(() => {
              if (!this.busy) {
                this.onDelete();
              }
            })
          }
        }
        .height(38)
        .padding({ left: 6, right: 6 })
        .borderRadius(19)
        .backgroundColor($r('app.color.glass_wheel_bg'))
        .backgroundBlurStyle(GlassSurfaceHelper.supportsLiveBlur() ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
        .border({ width: 0.75, color: $r('app.color.glass_dock_border') })
        .shadow({ radius: 16, color: '#33000000', offsetX: 0, offsetY: 5 })
        .position({
          x: Math.max(12, Math.min(this.containerWidth - 180, this.centerX() - (this.canEdit && this.canDelete ? 82 : 44))),
          y: this.authorBarY()
        })
        .onClick(() => {})
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#73000000')
    .onClick(() => {
      this.onDismiss();
    })
  }
}
