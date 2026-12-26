# PKUBBS for HarmonyOS (Unofficial)

> **Unofficial Notice:** This project is an **independent, unofficial, open-source third-party client** for Peking University BBS (`https://bbs.pku.edu.cn`). It is **not affiliated with, endorsed by, or maintained by Peking University or PKU BBS**.

## Overview

- **Bundle Name:** `io.github.vdmont.pkubbs_unofficial`
- **Version:** `1.0.0` (`v1.0.0-mvp` — Phase 1 Read-Only MVP)
- **License:** [MIT](LICENSE)
- **Target Platform:** Native HarmonyOS (`compatibleSdkVersion: 6.0.0(20)`, compiled on DevEco Studio `26.0.1.450` / `HarmonyOS 26.0.1` API 26 SDK / Hvigor `6.26.22`)
- **Architecture:** ArkTS (strict mode), ArkUI, Stage Model (`entry` HAP + `commons/*` HARs + `data/bbs_datasource` HAR)
- **Authentication:** Read-only embedded ArkWeb login directly against `bbs.pku.edu.cn` / PKU IAAA unified identity verification with host-scoped Cookie management. **Zero plaintext passwords handled or stored.**
- **Localization:** Simplified Chinese (`zh_CN`) MVP with 100% externalized `$r('app.string.*')` resources (`169` keys) and a reserved `TranslationProvider` port for future multilingual expansion.

## Current Status — Phase 1 Read-Only MVP Complete (`v1.0.0-mvp`)

- **Unofficial Disclaimer & Onboarding** (`DisclaimerView`, persistent banner, Settings → About)
- **PKU IAAA WebView Login & Cookie Bridge** (`LoginWebViewView`, `SessionCookieManager`, verified `/home` check, cold-start persistence, complete logout wipe)
- **Live Top Ten & Hot Boards** (`TopTenView`, startup `/home` prefetch hand-off eliminating duplicate cold-start fetch)
- **Board Zones & Directory** (`BoardsView`, verified zone `slug` filtering, instant local filter)
- **Paginated Board Thread Lists** (`BoardThreadsPage`, pinned badges, attachment icons, board favorites)
- **Floor-by-Floor Thread Detail & Replies** (`ThreadDetailPageView`, real usernames, circular avatars, quotes, OP-only filter, persisted **按时间 / 楼层树** reply layout toggle with nested-count feedback, authenticated/cookie-free inline images with `1600 px` downsampling + full-screen lightbox, scoped **在网页中打开原帖** fallback)
- **3-Tab Search** (`SearchPage`: instant boards, offline cached/favorite threads full-text search, scoped live web search bridge logging masked `[M02-SEARCH]` route templates)
- **Local Favorites (`@kit.ArkData` `relationalStore`)** (`FavoritesView`, `pkubbs_favorites.db`, zero server writes)
- **Multi-Tier Read Cache & Performance** (`LruCache` L1 + bounded `ReadCacheStore` L2 `pkubbs_read_cache.db`, instant cache-first + SWR, dedicated image RCP session with `45 s` timeout & `15 MB` cap + cancel-on-exit, `24 MB` / `8 MB` image byte LRU caches)
- **Settings & Accessibility** (Light/Dark/System theme, Font Size S–XL, Image Load Policy `始终自动` / `仅 Wi-Fi` / `手动点按`, Cache Clear, Developer Diagnostics console)

## Module Structure

- `entry/` — Phone-first HAP UI shell (`Navigation` split-ready hooks for Pad / 2-in-1 / PC)
- `commons/common_core/` — Shared models, errors, `SafeLogger` redaction, `BreakpointHelper`, `TranslationProvider` port
- `commons/common_network/` — `HostAllowlist`, `RateLimiter`, `SessionCookieManager`, `HtmlStructureInspector`, separated `BbsHttpClient` (cookies scoped strictly to `https://bbs.pku.edu.cn`) & `UnauthenticatedHttpClient` (zero cookies)
- `commons/common_storage/` — `AppPreferencesStore`, `FavoritesStore`, bounded `ReadCacheStore`
- `commons/common_ui/` — Native HarmonyOS `DesignTokens` & `UnofficialBanner`
- `data/bbs_datasource/` — Strict-ArkTS Nuxt 3 devalue + SSR HTML dual-layer parsers, `ThreadTreeBuilder`, `LruCache`, and `PkuBbsRepository`

## Project Documentation

- [PRD.md](PRD.md) — Product requirements, scope, user flows, NFRs, and verification statuses
- [ROADMAP.md](ROADMAP.md) — Phased iteration plan (Phase 0 → Phase 3)
- [ARCHITECTURE.md](ARCHITECTURE.md) — Module layout, networking/cookie bridge, storage, and security boundaries
- [DEVLOG.md](DEVLOG.md) — Chronological engineering log
- [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) — Native HarmonyOS tokens, symbols, and non-Vulkan Emulator compatibility notes
- [docs/REAL_DEVICE_QA.md](docs/REAL_DEVICE_QA.md) — Physical HarmonyOS 6.0+ smartphone signing & QA runbook
- [docs/spikes/01-iaaa-webview-cookie-spike.md](docs/spikes/01-iaaa-webview-cookie-spike.md) — Verified M0.1 & M0.2 PKU IAAA / Nuxt SSR findings

## Running in DevEco Studio

### Emulator
1. Open this folder in **DevEco Studio `26.0.1`** or later.
2. Sync modules (`ohpm install --all`).
3. Launch a **HarmonyOS 6.0+ Phone Emulator** and run the `entry` module (unsigned debug HAP installs directly via `hdc install -r`).

### Physical HarmonyOS Phone
See [docs/REAL_DEVICE_QA.md](docs/REAL_DEVICE_QA.md) for automatic signing configuration (`File → Project Structure → Project → Signing Configs`) and the real-device QA checklist.

## Privacy & Ethics

- Zero plaintext password forms or credential capture.
- Zero extraction of external desktop browser cookies.
- BBS cookies are strictly isolated to `https://bbs.pku.edu.cn` inside `BbsHttpClient`; external HTTPS images and future translation providers use cookie-free `UnauthenticatedHttpClient`.
- Conservative request throttling, zero background scraping, zero telemetry.
