const storageLocal: LocalStorage = new LocalStorage();

@Entry(storageLocal)
@Component
struct TopTenCard {
  @LocalStorageProp('hasData') hasData: boolean = false;
  @LocalStorageProp('updatedAtText') updatedAtText: string = '';
  @LocalStorageProp('maxItems') maxItems: number = 3;
  @LocalStorageProp('itemCount') itemCount: number = 0;

  @LocalStorageProp('t0Title') t0Title: string = '';
  @LocalStorageProp('t0Board') t0Board: string = '';
  @LocalStorageProp('t0Path') t0Path: string = '';

  @LocalStorageProp('t1Title') t1Title: string = '';
  @LocalStorageProp('t1Board') t1Board: string = '';
  @LocalStorageProp('t1Path') t1Path: string = '';

  @LocalStorageProp('t2Title') t2Title: string = '';
  @LocalStorageProp('t2Board') t2Board: string = '';
  @LocalStorageProp('t2Path') t2Path: string = '';

  @LocalStorageProp('t3Title') t3Title: string = '';
  @LocalStorageProp('t3Board') t3Board: string = '';
  @LocalStorageProp('t3Path') t3Path: string = '';

  @LocalStorageProp('t4Title') t4Title: string = '';
  @LocalStorageProp('t4Board') t4Board: string = '';
  @LocalStorageProp('t4Path') t4Path: string = '';

  @LocalStorageProp('t5Title') t5Title: string = '';
  @LocalStorageProp('t5Board') t5Board: string = '';
  @LocalStorageProp('t5Path') t5Path: string = '';

  private rankBg(rank: number): ResourceColor {
    if (rank === 1) {
      return '#E84026';
    }
    if (rank === 2) {
      return '#ED6F21';
    }
    if (rank === 3) {
      return '#0A59F7';
    }
    return $r('app.color.bg_primary');
  }

  private rankColor(rank: number): ResourceColor {
    if (rank <= 3) {
      return Color.White;
    }
    return $r('app.color.text_secondary');
  }

  private openApp(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {}
    });
  }

  private openThread(detailPath: string, title: string, boardName: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        widgetDetailPath: detailPath,
        widgetTitle: title,
        widgetBoardName: boardName
      }
    });
  }

  @Builder
  private CardRow(rank: number, title: string, board: string, detailPath: string) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(`${rank}`)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.rankColor(rank))
      }
      .width(18)
      .height(18)
      .borderRadius(9)
      .backgroundColor(this.rankBg(rank))

      Text(title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (board.length > 0) {
        Text(board)
          .fontSize(10)
          .fontColor($r('app.color.accent_primary'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.bg_primary'))
          .borderRadius(6)
          .maxLines(1)
      }
    }
    .width('100%')
    .padding({ top: 5, bottom: 5 })
    .onClick(() => {
      if (detailPath.length > 0) {
        this.openThread(detailPath, title, board);
      } else {
        this.openApp();
      }
    })
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text($r('app.string.widget_topten_header'))
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)

        Text($r('app.string.widget_unofficial_tag'))
          .fontSize(9)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .backgroundColor($r('app.color.bg_primary'))
          .borderRadius(4)

        Blank()

        if (this.hasData && this.updatedAtText.length > 0) {
          Text(this.updatedAtText)
            .fontSize(10)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .width('100%')
      .onClick(() => {
        this.openApp();
      })

      Divider()
        .color($r('app.color.border_subtle'))
        .strokeWidth(0.5)

      if (!this.hasData || this.itemCount <= 0) {
        Column({ space: 8 }) {
          Text($r('app.string.widget_empty_hint'))
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')

          Text($r('app.string.widget_open_to_refresh'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.accent_primary'))
            .borderRadius(999)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.openApp();
        })
      } else {
        Column({ space: 2 }) {
          if (this.t0Title.length > 0) {
            this.CardRow(1, this.t0Title, this.t0Board, this.t0Path)
          }
          if (this.t1Title.length > 0) {
            this.CardRow(2, this.t1Title, this.t1Board, this.t1Path)
          }
          if (this.t2Title.length > 0) {
            this.CardRow(3, this.t2Title, this.t2Board, this.t2Path)
          }
          if (this.maxItems >= 6) {
            if (this.t3Title.length > 0) {
              this.CardRow(4, this.t3Title, this.t3Board, this.t3Path)
            }
            if (this.t4Title.length > 0) {
              this.CardRow(5, this.t4Title, this.t4Board, this.t4Path)
            }
            if (this.t5Title.length > 0) {
              this.CardRow(6, this.t5Title, this.t5Board, this.t5Path)
            }
          }
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.SpaceEvenly)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_surface'))
  }
}
