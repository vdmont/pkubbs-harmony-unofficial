import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window } from '@kit.ArkUI';
import {
  APP_STORAGE_AUTH_STATE,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_DISCLAIMER_VERSION,
  APP_STORAGE_FAVORITES_VERSION,
  APP_STORAGE_FONT_SCALE,
  APP_STORAGE_IMAGE_POLICY,
  APP_STORAGE_THREAD_LAYOUT,
  APP_STORAGE_THEME_MODE,
  BreakpointHelper,
  BreakpointType,
  FontScaleLevel,
  ImageLoadPolicy,
  SafeLogger,
  SessionStatus,
  ThemeMode,
  ThreadLayoutMode
} from '@pkubbs/common_core';
import { AppServices } from '../services/AppServices';

function toColorMode(mode: ThemeMode): ConfigurationConstant.ColorMode {
  if (mode === ThemeMode.LIGHT) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  }
  if (mode === ThemeMode.DARK) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
}

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    SafeLogger.info('EntryAbility onCreate');
    try {
      webview.WebviewController.initializeWebEngine();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`WebEngine init warning: code=${bizErr.code}`);
    }
    this.bootstrapPreferencesAndSession();
  }

  private async bootstrapPreferencesAndSession(): Promise<void> {
    await AppServices.preferencesStore.init(this.context.getApplicationContext());
    await AppServices.favoritesStore.init(this.context.getApplicationContext());
    await AppServices.readCacheStore.init(this.context.getApplicationContext());
    AppStorage.setOrCreate(APP_STORAGE_FAVORITES_VERSION, 0);
    const acceptedVersion: number = AppServices.preferencesStore.getDisclaimerAcceptedVersion();
    const themeMode: ThemeMode = AppServices.preferencesStore.getThemeMode();
    const fontScale: FontScaleLevel = AppServices.preferencesStore.getFontScaleLevel();
    const imagePolicy: ImageLoadPolicy = AppServices.preferencesStore.getImageLoadPolicy();
    const threadLayout: ThreadLayoutMode = AppServices.preferencesStore.getThreadLayoutMode();

    AppStorage.setOrCreate(APP_STORAGE_DISCLAIMER_VERSION, acceptedVersion);
    AppStorage.setOrCreate(APP_STORAGE_THEME_MODE, themeMode);
    AppStorage.setOrCreate(APP_STORAGE_FONT_SCALE, fontScale);
    AppStorage.setOrCreate(APP_STORAGE_IMAGE_POLICY, imagePolicy);
    AppStorage.setOrCreate(APP_STORAGE_THREAD_LAYOUT, threadLayout);

    try {
      this.context.getApplicationContext().setColorMode(toColorMode(themeMode));
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`setColorMode failed: code=${bizErr.code}`);
    }

    const session: SessionStatus = AppServices.cookieManager.syncFromWebView();
    AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, session.state);
    if (session.cookieCount > 0) {
      await AppServices.bbsHttpClient.verifyAuthenticatedHome();
      AppStorage.setOrCreate(APP_STORAGE_AUTH_STATE, AppServices.cookieManager.getStatus().state);
    }
  }

  private updateBreakpointFromPx(widthPx: number): void {
    try {
      const density: number = display.getDefaultDisplaySync().densityPixels;
      const widthVp: number = density > 0 ? widthPx / density : widthPx;
      const bp: BreakpointType = BreakpointHelper.fromWidthVp(widthVp);
      AppStorage.setOrCreate(APP_STORAGE_BREAKPOINT, bp);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Breakpoint update failed: code=${bizErr.code}`);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    SafeLogger.info('EntryAbility onWindowStageCreate');
    AppStorage.setOrCreate(APP_STORAGE_BREAKPOINT, BreakpointType.SM);

    try {
      const win: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = win;
      this.updateBreakpointFromPx(win.getWindowProperties().windowRect.width);
      win.on('windowSizeChange', (newSize: window.Size) => {
        this.updateBreakpointFromPx(newSize.width);
      });
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Window size listener setup failed: code=${bizErr.code}`);
    }

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        SafeLogger.error(`Failed to load Index: code=${err.code}`);
        return;
      }
      SafeLogger.info('Loaded pages/Index');
    });
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('windowSizeChange');
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`windowSizeChange detach warning: code=${bizErr.code}`);
      }
      this.mainWindow = null;
    }
  }

  onDestroy(): void {
    AppServices.dispose();
    SafeLogger.info('EntryAbility onDestroy');
  }
}
