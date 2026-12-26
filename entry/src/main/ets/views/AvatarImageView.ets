import { image } from '@kit.ImageKit';
import { HostAllowlist, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { AppServices } from '../services/AppServices';

@Component
export struct AvatarImageView {
  @Prop avatarUrl: string = '';
  @State pixelMap: image.PixelMap | null = null;
  private imageSource: image.ImageSource | null = null;
  private isDisposed: boolean = false;

  aboutToAppear(): void {
    this.isDisposed = false;
    this.loadAvatar();
  }

  aboutToDisappear(): void {
    this.isDisposed = true;
    this.releaseResources();
  }

  private releaseResources(): void {
    if (this.pixelMap !== null) {
      this.pixelMap.release();
      this.pixelMap = null;
    }
    if (this.imageSource !== null) {
      this.imageSource.release();
      this.imageSource = null;
    }
  }

  private async loadAvatar(): Promise<void> {
    if (this.avatarUrl.length === 0) {
      return;
    }
    try {
      const bbsResolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, this.avatarUrl);
      let buffer: ArrayBuffer;
      if (bbsResolved !== null) {
        buffer = await AppServices.bbsHttpClient.getBytes(bbsResolved, 1024 * 1024);
      } else if (this.avatarUrl.toLowerCase().startsWith('https://')) {
        buffer = await AppServices.unauthenticatedHttpClient.getBytes(this.avatarUrl, 1024 * 1024);
      } else {
        return;
      }
      if (this.isDisposed) {
        return;
      }
      const source: image.ImageSource = image.createImageSource(buffer);
      const pm: image.PixelMap = await source.createPixelMap();
      if (this.isDisposed) {
        pm.release();
        source.release();
        return;
      }
      this.releaseResources();
      this.imageSource = source;
      this.pixelMap = pm;
    } catch (_err) {
      // Quietly keep crisp native person symbol fallback on avatar fetch failure
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.pixelMap !== null) {
        Image(this.pixelMap)
          .width(30)
          .height(30)
          .objectFit(ImageFit.Cover)
          .borderRadius(15)
      } else {
        SymbolGlyph($r('sys.symbol.person_fill'))
          .fontSize(16)
          .fontColor([$r('sys.color.icon_secondary')])
      }
    }
    .width(30)
    .height(30)
    .borderRadius(15)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
  }
}
