import { BreakpointHelper, FontScaleLevel } from '@pkubbs/common_core';

export class DesignTokens {
  static readonly SPACE_XS: number = 4;
  static readonly SPACE_SM: number = 8;
  static readonly CARD_GAP: number = 12;
  static readonly SPACE_MD: number = 16;
  static readonly SPACE_LG: number = 24;

  static readonly RADIUS_SM: number = 12;
  static readonly RADIUS_CONTROL: number = 16;
  static readonly RADIUS_CARD: number = 20;
  static readonly RADIUS_CAPSULE: number = 999;

  static readonly MIN_TOUCH_TARGET: number = 48;
  static readonly LIST_ROW_HEIGHT: number = 56;
  static readonly MAX_READ_WIDTH_VP: number = 760;

  static scaledFont(baseFp: number, level: FontScaleLevel): number {
    return baseFp * BreakpointHelper.getFontScaleMultiplier(level);
  }
}
