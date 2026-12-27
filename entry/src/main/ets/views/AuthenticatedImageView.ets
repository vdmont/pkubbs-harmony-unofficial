import { image } from '@kit.ImageKit';
import { connection } from '@kit.NetworkKit';
import { APP_STORAGE_IMAGE_POLICY, ImageLoadPolicy, SafeLogger } from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '@pkubbs/common_network';
import { DesignTokens } from '@pkubbs/common_ui';
import { AppServices } from '../services/AppServices';

@Component
export struct AuthenticatedImageView {
  @StorageProp(APP_STORAGE_IMAGE_POLICY) imagePolicy: ImageLoadPolicy = ImageLoadPolicy.ALWAYS;
  @Prop imageUrl: string = '';
  @Prop filename: string = '';
  @State pixelMap: image.PixelMap | null = null;
  @State isLoading: boolean = false;
  @State loadFailed: boolean = false;
  @State awaitingManualTap: boolean = false;
  private imageSource: image.ImageSource | null = null;
  private rawPixelMap: image.PixelMap | null = null;
  private rawBytes: ArrayBuffer | null = null;
  private isDisposed: boolean = false;
  onOpenFullScreen: (pm: image.PixelMap, label: string, imageUrl: string, rawBytes: ArrayBuffer | null) => void = () => {};

  aboutToAppear(): void {
    this.isDisposed = false;
    this.tryLoadOfflineOrPolicy();
  }

  private async tryLoadOfflineOrPolicy(): Promise<void> {
    if (this.imageUrl.length > 0 && AppServices.offlineMediaStore.hasImage(this.imageUrl)) {
      await this.loadImage();
      return;
    }
    if (this.shouldAutoLoad()) {
      await this.loadImage();
    } else {
      this.awaitingManualTap = true;
    }
  }

  aboutToDisappear(): void {
    this.isDisposed = true;
    this.releaseResources();
  }

  private shouldAutoLoad(): boolean {
    if (this.imagePolicy === ImageLoadPolicy.ALWAYS) {
      return true;
    }
    if (this.imagePolicy === ImageLoadPolicy.MANUAL) {
      return false;
    }
    try {
      const netHandle: connection.NetHandle = connection.getDefaultNetSync();
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(netHandle);
      return caps.bearerTypes.includes(connection.NetBearType.BEARER_WIFI);
    } catch (_err) {
      return false;
    }
  }

  private releaseResources(): void {
    if (this.pixelMap !== null) {
      this.pixelMap.release();
      this.pixelMap = null;
    }
    this.rawPixelMap = null;
    if (this.imageSource !== null) {
      this.imageSource.release();
      this.imageSource = null;
    }
  }

  private async loadImage(): Promise<void> {
    if (this.isLoading || this.imageUrl.length === 0) {
      return;
    }
    this.awaitingManualTap = false;
    this.isLoading = true;
    this.loadFailed = false;
    try {
      let buffer: ArrayBuffer | null = await AppServices.offlineMediaStore.loadImageBytes(this.imageUrl);
      if (buffer === null) {
        const bbsResolved: string | null = HostAllowlist.resolveBbsRelativePath(PKU_BBS_ORIGIN, this.imageUrl);
        if (bbsResolved !== null) {
          buffer = await AppServices.bbsHttpClient.getBytes(bbsResolved);
        } else if (this.imageUrl.toLowerCase().startsWith('https://')) {
          // Strictly cookie-free client for external image hosts (PKU cookies never leak)
          buffer = await AppServices.unauthenticatedHttpClient.getBytes(this.imageUrl);
        } else {
          this.loadFailed = true;
          return;
        }
      }
      if (this.isDisposed) {
        return;
      }
      const source: image.ImageSource = image.createImageSource(buffer);
      let pm: image.PixelMap;
      try {
        const info: image.ImageInfo = await source.getImageInfo();
        const maxEdge: number = 1600;
        const origW: number = info.size.width;
        const origH: number = info.size.height;
        if (origW > maxEdge || origH > maxEdge) {
          const scale: number = maxEdge / Math.max(origW, origH);
          const targetW: number = Math.max(1, Math.round(origW * scale));
          const targetH: number = Math.max(1, Math.round(origH * scale));
          pm = await source.createPixelMap({ desiredSize: { width: targetW, height: targetH } });
        } else {
          pm = await source.createPixelMap();
        }
      } catch (_infoErr) {
        pm = await source.createPixelMap();
      }
      if (this.isDisposed) {
        pm.release();
        source.release();
        return;
      }
      this.releaseResources();
      this.imageSource = source;
      this.rawPixelMap = pm;
      this.rawBytes = buffer;
      this.pixelMap = pm;
    } catch (err) {
      if (this.isDisposed) {
        return;
      }
      SafeLogger.warn(`AuthenticatedImageView load failed: ${String(err)}`);
      this.loadFailed = true;
    } finally {
      if (!this.isDisposed) {
        this.isLoading = false;
      }
    }
  }

  build() {
    Column() {
      if (this.pixelMap !== null) {
        Image(this.pixelMap)
          .width('100%')
          .constraintSize({ maxHeight: 280 })
          .objectFit(ImageFit.Contain)
          .borderRadius(12)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            const pmToOpen: image.PixelMap | null = this.rawPixelMap !== null ? this.rawPixelMap : this.pixelMap;
            if (pmToOpen !== null) {
              this.onOpenFullScreen(pmToOpen, this.filename, this.imageUrl, this.rawBytes);
            }
          })
      } else if (this.awaitingManualTap) {
        Row({ space: DesignTokens.SPACE_SM }) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(16)
            .fontColor([$r('sys.color.brand')])
          Text($r('app.string.thread_image_tap_to_load'))
            .fontSize(12)
            .fontColor($r('sys.color.brand'))
        }
        .width('100%')
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(12)
        .onClick(() => {
          this.loadImage();
        })
      } else if (this.loadFailed) {
        Row({ space: DesignTokens.SPACE_SM }) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(16)
            .fontColor([$r('sys.color.alert')])
          Text($r('app.string.thread_image_load_failed'))
            .fontSize(12)
            .fontColor($r('sys.color.alert'))
        }
        .width('100%')
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(12)
        .onClick(() => {
          this.loadImage();
        })
      } else {
        Row({ space: DesignTokens.SPACE_SM }) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(16)
            .fontColor([$r('sys.color.icon_secondary')])
          Text($r('app.string.thread_image_loading'))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(12)
      }
    }
    .width('100%')
  }
}
