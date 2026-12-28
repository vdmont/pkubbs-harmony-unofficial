import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeLogger } from '@pkubbs/common_core';

/**
 * Sandboxed offline KaTeX formula & inline-math renderer (Option L1, MIT).
 * Loads strictly local $rawfile('katex/math.html') with zero external network access.
 */
@Component
export struct KaTeXFormulaView {
  @Prop mode: string = 'block';
  @Prop @Watch('onPayloadChanged') latex: string = '';
  @Prop @Watch('onPayloadChanged') katexHtml: string = '';
  @Prop @Watch('onPayloadChanged') segmentsJson: string = '';
  @Prop @Watch('onPayloadChanged') fontSize: number = 15;
  @Prop @Watch('onPayloadChanged') isDark: boolean = false;
  @State measuredHeight: number = 36;
  private webController: webview.WebviewController = new webview.WebviewController();
  private pageReady: boolean = false;
  private isDisappeared: boolean = false;

  aboutToAppear(): void {
    this.isDisappeared = false;
    this.measuredHeight = this.mode === 'block' ? 56 : 30;
  }

  aboutToDisappear(): void {
    this.isDisappeared = true;
    this.pageReady = false;
  }

  private onPayloadChanged(): void {
    if (this.pageReady && !this.isDisappeared) {
      this.renderNow();
    }
  }

  private renderNow(): void {
    if (this.isDisappeared || !this.pageReady) {
      return;
    }
    const payloadObj: Record<string, Object> = {
      'mode': this.mode,
      'dark': this.isDark,
      'fontSize': this.fontSize
    };
    if (this.mode === 'block') {
      payloadObj['latex'] = this.latex;
      if (this.katexHtml.length > 0) {
        payloadObj['katexHtml'] = this.katexHtml;
      }
    } else {
      try {
        payloadObj['segments'] = JSON.parse(this.segmentsJson) as Object;
      } catch (_err) {
        payloadObj['segments'] = [];
      }
    }
    const serialized: string = JSON.stringify(JSON.stringify(payloadObj));
    const script: string = `window.renderMathPayload(${serialized});`;
    try {
      this.webController.runJavaScript(script, (err: BusinessError | null | undefined, result: string) => {
        if (this.isDisappeared) {
          return;
        }
        if (err !== null && err !== undefined) {
          SafeLogger.warn(`KaTeX render JS error: code=${err.code ?? 0}`);
          return;
        }
        const cleaned: string = (result ?? '').replace(/"/g, '').trim();
        const parsed: number = parseInt(cleaned, 10);
        if (!isNaN(parsed) && parsed >= 18 && parsed <= 1600) {
          this.measuredHeight = parsed;
        }
      });
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`KaTeX runJavaScript failed: code=${bizErr.code}`);
    }
  }

  build() {
    Web({ src: $rawfile('katex/math.html'), controller: this.webController })
      .width('100%')
      .height(this.measuredHeight)
      .backgroundColor(Color.Transparent)
      .javaScriptAccess(true)
      .domStorageAccess(false)
      .fileAccess(false)
      .geolocationAccess(false)
      .mixedMode(MixedMode.None)
      .zoomAccess(false)
      .verticalScrollBarAccess(false)
      .horizontalScrollBarAccess(this.mode === 'block')
      .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
        const reqUrl: string = event.data.getRequestUrl().trim().toLowerCase();
        if (reqUrl.startsWith('resource://') || reqUrl.startsWith('data:') || reqUrl === 'about:blank') {
          return false;
        }
        return true;
      })
      .onPageEnd(() => {
        if (this.isDisappeared) {
          return;
        }
        this.pageReady = true;
        this.renderNow();
      })
  }
}
