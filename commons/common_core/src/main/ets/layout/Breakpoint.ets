export enum BreakpointType {
  XS = 'xs',
  SM = 'sm',
  MD = 'md',
  LG = 'lg',
  XL = 'xl'
}

export enum ThemeMode {
  SYSTEM = 'system',
  LIGHT = 'light',
  DARK = 'dark'
}

export enum FontScaleLevel {
  SMALL = 'small',
  DEFAULT = 'default',
  LARGE = 'large',
  XLARGE = 'xlarge'
}

export enum ImageLoadPolicy {
  ALWAYS = 'always',
  WIFI_ONLY = 'wifi_only',
  MANUAL = 'manual'
}

export enum ThreadLayoutMode {
  FLAT = 'flat',
  TREE = 'tree'
}

export const APP_STORAGE_BREAKPOINT: string = 'pkubbs_current_breakpoint';
export const APP_STORAGE_FONT_SCALE: string = 'pkubbs_font_scale_level';
export const APP_STORAGE_THEME_MODE: string = 'pkubbs_theme_mode';
export const APP_STORAGE_DISCLAIMER_VERSION: string = 'pkubbs_disclaimer_accepted_version';
export const APP_STORAGE_AUTH_STATE: string = 'pkubbs_auth_state';
export const APP_STORAGE_FAVORITES_VERSION: string = 'pkubbs_favorites_version';
export const APP_STORAGE_IMAGE_POLICY: string = 'pkubbs_image_load_policy';
export const APP_STORAGE_THREAD_LAYOUT: string = 'pkubbs_thread_layout_mode';
export const CURRENT_DISCLAIMER_VERSION: number = 1;

export class BreakpointHelper {
  static fromWidthVp(widthVp: number): BreakpointType {
    if (widthVp < 320) {
      return BreakpointType.XS;
    }
    if (widthVp < 600) {
      return BreakpointType.SM;
    }
    if (widthVp < 840) {
      return BreakpointType.MD;
    }
    if (widthVp < 1440) {
      return BreakpointType.LG;
    }
    return BreakpointType.XL;
  }

  static isSplitCapable(bp: BreakpointType): boolean {
    return bp === BreakpointType.MD || bp === BreakpointType.LG || bp === BreakpointType.XL;
  }

  static getFontScaleMultiplier(level: FontScaleLevel): number {
    switch (level) {
      case FontScaleLevel.SMALL:
        return 0.875;
      case FontScaleLevel.LARGE:
        return 1.15;
      case FontScaleLevel.XLARGE:
        return 1.3;
      default:
        return 1.0;
    }
  }
}
