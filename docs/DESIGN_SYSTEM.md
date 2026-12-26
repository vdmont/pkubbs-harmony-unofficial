# Native HarmonyOS Design System — PKUBBS (`未名阅读`)

> **Status:** Active Baseline (v1.0)  
> **Target:** HarmonyOS `6.0.0(20)`+ (verified against installed `HarmonyOS 26.0.1` `sysResource.js` & `@kit.UIDesignKit`)  
> **Goal:** Make the app look, feel, and behave like a genuine first-party HarmonyOS application—calm, legible, tactile, light/dark adaptive, and jitter-free.

---

## 1. Core Principles

1. **System-First Semantic Palette:** Prefer HarmonyOS `sys.color.*` tokens over custom hardcoded hex colors so Light Mode, Dark Mode, and high-contrast themes adapt seamlessly like native system apps.
2. **Vector Symbols Over Bitmaps:** Use ArkUI `SymbolGlyph($r('sys.symbol.*'))` so icons scale crisply with font size, match native stroke weight, and adapt automatically to active/inactive colors.
3. **Grouped Inset Cards & Calm Hierarchy:** Use a soft canvas (`background_secondary`) with `20vp` rounded cards (`comp_background_list_card`) and subtle hairline dividers (`comp_divider`) instead of heavy stacked buttons and dense borders.
4. **Capsule Interactive Affordances:** Primary actions use `ButtonType.Capsule`; option selectors use capsule segmented pills (`comp_background_tertiary` track + elevated active pill).
5. **Clean Solid Surfaces & Crisp Hairlines (Emulator GPU Compatibility):** Bottom `Tabs` navigation uses solid `$r('sys.color.comp_background_list_card')` with a crisp `0.5vp` `$r('sys.color.comp_divider')` top border rather than real-time `BlurStyle` shaders. *(On non-Vulkan HarmonyOS Emulators where `hw.gpu.vulkan: "false"`, backdrop `BlurStyle`, `.clip(true)` + `.stateStyles` on rounded `Column` cards inside `Scroll`, and continuous GPU-shader `LoadingProgress()` can trigger ANGLE triangle/scanline artifacts. Subtle `BlurStyle` / `HdsNavigation` scroll blur can be selectively re-evaluated on physical Vulkan devices in Phase 3.)*
6. **Zero Layout Shift / Zero Blink:** Never dynamically insert/remove loading text between buttons or fade out unrelated buttons via `.enabled(false)` during short async calls. Reserve fixed-height status rows with clean `SymbolGlyph` status icons (`sys.symbol.arrow_clockwise` / `sys.symbol.checkmark_circle_fill`) and guard re-entrancy inside `onClick`.

---

## 2. Verified Token Palette (`sys.color.*`)

| Role | Token | Usage |
| :--- | :--- | :--- |
| Page Canvas | `$r('sys.color.background_secondary')` | Screen background beneath grouped cards |
| Grouped Card Surface | `$r('sys.color.comp_background_list_card')` | Rounded `20vp` settings, info, and feed cards |
| Segmented / Subtle Fill | `$r('sys.color.comp_background_tertiary')` | Capsule pill tracks, icon badges, inline code/status pills |
| Hairline Separator | `$r('sys.color.comp_divider')` | `0.5vp` row dividers inside grouped cards |
| Primary Text | `$r('sys.color.font_primary')` | Large titles (`28fp`), card headings, body text |
| Secondary Text | `$r('sys.color.font_secondary')` | Section labels, metadata, hints |
| Tertiary Text | `$r('sys.color.font_tertiary')` | Timestamps, muted counters |
| Text on Brand Button | `$r('sys.color.font_on_primary')` | Labels inside filled capsule CTA buttons |
| Brand Accent | `$r('sys.color.brand')` | Primary actions, active segmented/tab indicators |
| Warning | `$r('sys.color.warning')` | Unofficial badge icon / login redirect warning |
| Destructive / Offline | `$r('sys.color.alert')` | Logout/clear actions and offline indicator |
| Active / Inactive Icon | `$r('sys.color.icon_emphasize')` / `$r('sys.color.icon_secondary')` | Bottom tab icons & list row glyphs |

---

## 3. Verified Native Icon Set (`SymbolGlyph` + `sys.symbol.*`)

| Meaning | Token |
| :--- | :--- |
| Top Ten (Inactive / Active) | `sys.symbol.flame` / `sys.symbol.flame_fill` |
| Boards | `sys.symbol.square_grid_2x2` |
| Favorites (Inactive / Active) | `sys.symbol.star` / `sys.symbol.star_fill` |
| Settings (Inactive / Active) | `sys.symbol.gearshape` / `sys.symbol.gearshape_fill` |
| Account / Profile | `sys.symbol.person_fill` |
| Info / Unofficial Notice | `sys.symbol.info_circle` |
| Warning / Redirect Notice | `sys.symbol.exclamationmark_triangle` |
| Verified / Ready | `sys.symbol.checkmark_circle_fill` |
| Refresh / Reload | `sys.symbol.arrow_clockwise` |
| Clear / Logout | `sys.symbol.trash` |
| Row Disclosure | `sys.symbol.chevron_right` |
| Offline | `sys.symbol.wifi_slash` |

---

## 4. Layout & Geometry

- **Page Padding:** `16vp` horizontal (`SPACE_MD`), `12vp` gap between grouped cards (`CARD_GAP`).
- **Corner Radii:** `20vp` cards (`RADIUS_CARD`), `16vp` banners/containers (`RADIUS_CONTROL`), `999vp` capsule pills (`RADIUS_CAPSULE`).
- **Touch Targets:** Minimum `48vp × 48vp` (`56vp` standard grouped list row height).
- **Typography Scale:** Page title `28fp` bold, Card title `16fp` medium/bold, Row title `15fp`, Metadata/hint `12–13fp`, Tab label `10fp` — all reading text scales cleanly with user's `FontScaleLevel` (`0.875×` – `1.3×`).
- **Multi-Device Readiness:** `BreakpointHelper` + split-capable `Navigation` (`MAX_READ_WIDTH_VP = 760` reading measure on wide screens) prepare the app cleanly for HarmonyOS Pad, 2-in-1, and PC adaptation in Phase 3.
