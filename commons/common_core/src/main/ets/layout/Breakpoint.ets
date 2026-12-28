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

export enum BoardSortMode {
  TIME = 'time',
  HOT = 'hot'
}

export enum BoardFeedMode {
  CONTINUOUS = 'continuous',
  PAGED = 'paged'
}

export enum AppLanguage {
  SYSTEM = 'default',
  ZH_CN = 'zh-Hans-CN',
  EN_US = 'en-US',
  KO_KR = 'ko-KR',
  JA_JP = 'ja-JP'
}

export enum TranslationProviderKind {
  FREE_ONLINE = 'free_online',
  OPENAI_COMPATIBLE = 'openai_compatible'
}

export const APP_STORAGE_BREAKPOINT: string = 'pkubbs_current_breakpoint';
export const APP_STORAGE_FONT_SCALE: string = 'pkubbs_font_scale_level';
export const APP_STORAGE_THEME_MODE: string = 'pkubbs_theme_mode';
export const APP_STORAGE_DISCLAIMER_VERSION: string = 'pkubbs_disclaimer_accepted_version';
export const APP_STORAGE_AUTH_STATE: string = 'pkubbs_auth_state';
export const APP_STORAGE_FAVORITES_VERSION: string = 'pkubbs_favorites_version';
export const APP_STORAGE_IMAGE_POLICY: string = 'pkubbs_image_load_policy';
export const APP_STORAGE_THREAD_LAYOUT: string = 'pkubbs_thread_layout_mode';
export const APP_STORAGE_BOARD_SORT: string = 'pkubbs_board_sort_mode';
export const APP_STORAGE_BOARD_FEED: string = 'pkubbs_board_feed_mode';
export const APP_STORAGE_THREAD_FEED: string = 'pkubbs_thread_feed_mode';
export const APP_STORAGE_IS_DARK_MODE: string = 'pkubbs_is_dark_mode';
export const APP_STORAGE_BOOTSTRAP_READY: string = 'pkubbs_bootstrap_ready';
export const APP_STORAGE_UNREAD_COUNT: string = 'pkubbs_unread_count';
export const APP_STORAGE_PROFILE_VERSION: string = 'pkubbs_user_profile_version';
export const APP_STORAGE_FEED_REFRESH_VERSION: string = 'pkubbs_feed_refresh_version';
export const APP_STORAGE_APP_LANGUAGE: string = 'pkubbs_app_language';
export const APP_STORAGE_EFFECTIVE_LANG: string = 'pkubbs_effective_lang';
export const APP_STORAGE_BOARD_LOCALE_VERSION: string = 'pkubbs_board_locale_version';
export const APP_STORAGE_TRANSLATION_PROVIDER: string = 'pkubbs_translation_provider_kind';
export const APP_STORAGE_TRANSLATION_ENABLED: string = 'pkubbs_translation_enabled';
export const APP_STORAGE_TRANSLATION_CONFIGURED: string = 'pkubbs_translation_configured';
export const APP_STORAGE_TRANSLATION_TARGET: string = 'pkubbs_translation_target_lang';
export const APP_STORAGE_OFFLINE_VERSION: string = 'pkubbs_offline_threads_version';
export const APP_STORAGE_HISTORY_VERSION: string = 'pkubbs_reading_history_version';
export const APP_STORAGE_PENDING_DEEP_LINK: string = 'pkubbs_pending_deep_link';
export const APP_STORAGE_NAV_DEPTH: string = 'pkubbs_nav_depth';
export const CURRENT_DISCLAIMER_VERSION: number = 1;

export class AppLocaleHelper {
  static normalizeLangCode(raw: string): string {
    const lower: string = (raw ?? '').trim().toLowerCase();
    if (lower.startsWith('en')) {
      return 'en';
    }
    if (lower.startsWith('ko')) {
      return 'ko';
    }
    if (lower.startsWith('ja')) {
      return 'ja';
    }
    return 'zh';
  }

  static toHarmonyLocaleTag(code: string): string {
    const norm: string = AppLocaleHelper.normalizeLangCode(code);
    switch (norm) {
      case 'en':
        return 'en-US';
      case 'ko':
        return 'ko-KR';
      case 'ja':
        return 'ja-JP';
      default:
        return 'zh-Hans-CN';
    }
  }
}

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

  static navBarWidthVp(bp: BreakpointType): number {
    switch (bp) {
      case BreakpointType.MD:
        return 340;
      case BreakpointType.LG:
        return 420;
      case BreakpointType.XL:
        return 460;
      default:
        return 360;
    }
  }

  static maxReadWidthVp(bp: BreakpointType): number {
    switch (bp) {
      case BreakpointType.XL:
        return 920;
      case BreakpointType.LG:
        return 840;
      default:
        return 760;
    }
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
