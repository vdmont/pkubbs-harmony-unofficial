import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { FontScaleLevel, ImageLoadPolicy, SafeLogger, ThemeMode, ThreadLayoutMode } from '@pkubbs/common_core';

const PREFS_NAME: string = 'pkubbs_app_prefs';
const KEY_DISCLAIMER_VERSION: string = 'disclaimer_accepted_version';
const KEY_THEME_MODE: string = 'theme_mode';
const KEY_FONT_SCALE: string = 'font_scale_level';
const KEY_IMAGE_POLICY: string = 'image_load_policy';
const KEY_THREAD_LAYOUT: string = 'thread_layout_mode';

export class AppPreferencesStore {
  private prefs: preferences.Preferences | null = null;

  /**
   * Always pass ApplicationContext (not UIAbilityContext) to avoid memory leaks.
   */
  async init(context: common.Context): Promise<void> {
    if (this.prefs !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.prefs = await preferences.getPreferences(appContext, PREFS_NAME);
      SafeLogger.info('AppPreferencesStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`AppPreferencesStore init failed: code=${bizErr.code}`);
    }
  }

  getDisclaimerAcceptedVersion(): number {
    if (this.prefs === null) {
      return 0;
    }
    try {
      const value: preferences.ValueType = this.prefs.getSync(KEY_DISCLAIMER_VERSION, 0);
      return typeof value === 'number' ? value : 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read disclaimer version failed: code=${bizErr.code}`);
      return 0;
    }
  }

  async setDisclaimerAcceptedVersion(version: number): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_DISCLAIMER_VERSION, version);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save disclaimer version failed: code=${bizErr.code}`);
    }
  }

  getThemeMode(): ThemeMode {
    if (this.prefs === null) {
      return ThemeMode.SYSTEM;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_THEME_MODE, ThemeMode.SYSTEM);
      if (raw === ThemeMode.LIGHT) {
        return ThemeMode.LIGHT;
      }
      if (raw === ThemeMode.DARK) {
        return ThemeMode.DARK;
      }
      return ThemeMode.SYSTEM;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read theme mode failed: code=${bizErr.code}`);
      return ThemeMode.SYSTEM;
    }
  }

  async setThemeMode(mode: ThemeMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_THEME_MODE, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save theme mode failed: code=${bizErr.code}`);
    }
  }

  getFontScaleLevel(): FontScaleLevel {
    if (this.prefs === null) {
      return FontScaleLevel.DEFAULT;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_FONT_SCALE, FontScaleLevel.DEFAULT);
      if (raw === FontScaleLevel.SMALL) {
        return FontScaleLevel.SMALL;
      }
      if (raw === FontScaleLevel.LARGE) {
        return FontScaleLevel.LARGE;
      }
      if (raw === FontScaleLevel.XLARGE) {
        return FontScaleLevel.XLARGE;
      }
      return FontScaleLevel.DEFAULT;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read font scale failed: code=${bizErr.code}`);
      return FontScaleLevel.DEFAULT;
    }
  }

  async setFontScaleLevel(level: FontScaleLevel): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_FONT_SCALE, level);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save font scale failed: code=${bizErr.code}`);
    }
  }

  getImageLoadPolicy(): ImageLoadPolicy {
    if (this.prefs === null) {
      return ImageLoadPolicy.ALWAYS;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_IMAGE_POLICY, ImageLoadPolicy.ALWAYS);
      if (raw === ImageLoadPolicy.WIFI_ONLY) {
        return ImageLoadPolicy.WIFI_ONLY;
      }
      if (raw === ImageLoadPolicy.MANUAL) {
        return ImageLoadPolicy.MANUAL;
      }
      return ImageLoadPolicy.ALWAYS;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read image policy failed: code=${bizErr.code}`);
      return ImageLoadPolicy.ALWAYS;
    }
  }

  async setImageLoadPolicy(policy: ImageLoadPolicy): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_IMAGE_POLICY, policy);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save image policy failed: code=${bizErr.code}`);
    }
  }

  getThreadLayoutMode(): ThreadLayoutMode {
    if (this.prefs === null) {
      return ThreadLayoutMode.FLAT;
    }
    try {
      const raw: preferences.ValueType = this.prefs.getSync(KEY_THREAD_LAYOUT, ThreadLayoutMode.FLAT);
      if (raw === ThreadLayoutMode.TREE) {
        return ThreadLayoutMode.TREE;
      }
      return ThreadLayoutMode.FLAT;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`Read thread layout mode failed: code=${bizErr.code}`);
      return ThreadLayoutMode.FLAT;
    }
  }

  async setThreadLayoutMode(mode: ThreadLayoutMode): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      this.prefs.putSync(KEY_THREAD_LAYOUT, mode);
      await this.prefs.flush();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Save thread layout mode failed: code=${bizErr.code}`);
    }
  }
}
