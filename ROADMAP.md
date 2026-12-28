# Project Roadmap & Iteration Rhythm — PKUBBS for HarmonyOS

> **Status:** v1.0.0 — Released (2026-12-28)  
> **Last Updated:** 2026-12-28  
> **Bundle Name:** `io.github.vdmont.pkubbs_unofficial` | **License:** MIT  
> **Target Environment:** DevEco Studio `26.0.1.450` / `HarmonyOS 26.0.1` (API 26) / Hvigor `6.26.22`, `compatibleSdkVersion: 6.0.0(20)`+, DevEco Emulator first  
> **Guiding Principle:** Small, verifiable milestones; verify before building; Chinese read-only MVP (with PKU IAAA WebView login & clean i18n/multi-device ports) before write actions and multilingual expansion; update `DEVLOG.md` after every meaningful step.

---

## Iteration Rhythm & Working Cadence

Every milestone follows a tight 5-step loop:
1. **Scope Lock:** Confirm the milestone's exact acceptance criteria and open questions.
2. **Spike / Design (if unverified):** Validate unknown BBS / PKU IAAA or HarmonyOS SDK behavior with minimal experiments.
3. **Incremental Implementation:** Keep changes small, module-scoped, and strictly downward-dependent.
4. **Verification:** Run offline ArkTS unit/parser tests + manual checklist on **DevEco Studio Emulator** (and physical phone when available; never stress-testing live `bbs.pku.edu.cn`).
5. **Log & Review:** Record decisions, changed files, and next steps in `DEVLOG.md`, then review before starting the next milestone.

---

## Phase 0: Discovery, PKU IAAA WebView/Cookie Spike & Data-Source Feasibility

### Goals
- Eliminate technical unknowns around `bbs.pku.edu.cn` and PKU IAAA unified identity verification without guessing or fabricating APIs.
- Prove end-to-end **PKU IAAA WebView Login → `WebCookieManager` → `rcp` Cookie Bridge** on the DevEco Studio Emulator (never touching host PC Edge browser cookies).
- Determine the cleanest, most reliable, and most respectful read-only data strategy (structured JSON/XHR endpoints vs. HTML parsing vs. hybrid).
- Produce redacted sample fixtures so Phase 1 development and CI tests run completely offline.

### Small Milestones & Deliverables
- **M0.1 — PKU IAAA WebView Login & Cookie Spike (`docs/spikes/01-iaaa-webview-cookie-spike.md`)**
  - Verify exact login entry URL, PKU IAAA SSO redirect domain allowlist, CAPTCHA/MFA behavior in DevEco Emulator ArkWeb, and post-login landing URL (`[Needs Verification]`).
  - Prove in a minimal DevEco spike that `WebCookieManager.fetchCookieSync('https://bbs.pku.edu.cn')` captures all required session cookies (including verifying `HttpOnly` behavior), `rcp` authenticated requests succeed with injected cookies, `saveCookieAsync()` persists across app restart, and `clearAllCookiesSync()` performs a complete logout.
  - Document exact unauthenticated/expired-session response signature (guest redirect / HTTP status) so `AuthExpiryInterceptor` detects expiry reliably.
- **M0.2 — Authenticated BBS Read Endpoints & Data-Source Feasibility (`docs/spikes/02-data-source-feasibility.md`)**
  - Using the authenticated Emulator session (or user-provided redacted DevTools HAR observations with all cookies stripped), map read-only contracts for: Top Ten, Board Directory/Zones, Board Thread List, Thread Detail & Replies, Images/Attachments, and Search (`[Needs Verification]`).
  - Evaluate whether `bbs.pku.edu.cn` serves structured JSON XHR responses or HTML pages (or hybrid), verify encoding/pagination/quotes, and benchmark pure-ArkTS `TaskPool` parsing if HTML parsing is needed.
  - Capture **redacted, anonymized sample fixtures** (`tests/fixtures/`) stripping all cookies, tokens, and private user data.
- **M0.3 — Architecture & PRD Reconciliation**
  - Replace all resolved `[Needs Verification]` markers in `PRD.md` and `ARCHITECTURE.md` with verified Phase 0 findings; lock the Phase 1 implementation plan.

### Exit Criteria (Go/No-Go Gate for Phase 1)
- [x] Written spike report completed for M0.1 and M0.2 (`docs/spikes/01-iaaa-webview-cookie-spike.md`).
- [x] PKU IAAA WebView → `WebCookieManager` → `rcp` cookie sync, app-restart persistence, session-expiry detection, and clean logout proven working on DevEco Studio Emulator (zero plaintext password handling).
- [x] Every MVP read flow (Top Ten, Boards, Thread List, Thread Detail/Replies, Attachments; Search via local + scoped WebView bridge) has a verified data acquisition path.
- [x] Offline fixture/unit test scripts validated parser, LRU, tree-builder, allowlist, and resource-parity logic.
- [x] `PRD.md` and `ARCHITECTURE.md` updated with verified Phase 0 specs.

### Risks
- PKU IAAA SSO redirect chains, CAPTCHA/MFA prompts, or `HttpOnly`/`SameSite` cookies may behave subtly inside Emulator ArkWeb—mitigated by running M0.1 first before building app features.
- Upstream `bbs.pku.edu.cn` web client may mix HTML pages and undocumented JSON XHR payloads—mitigated by strict `BbsDataSource` adapter isolation.

---

## Phase 1: Read-Only MVP (Chinese-First, Phone-First, Extensible Ports Ready)

### Goals
- Ship a fast, stable, respectful, native HarmonyOS `6.0.0(20)`+ read-only client (`io.github.vdmont.pkubbs_unofficial`) for PKU BBS in Simplified Chinese (`zh_CN`), with mandatory PKU IAAA WebView login, full i18n resource hygiene + reserved `TranslationProvider` port, and clean architectural hooks for Pad/2-in-1/PC.

### Small Milestones & Deliverables
- **M1.1 — Project Skeleton, i18n/Multi-Device Ports & Design Foundation**
  - Initialize DevEco Studio Stage-model multi-module workspace (`entry` HAP + `commons/core`, `commons/network`, `commons/storage`, `commons/ui` + `data/bbs_datasource` + `features/*`), `bundleName: io.github.vdmont.pkubbs_unofficial`, `compatibleSdkVersion: "6.0.0(20)"`, MIT `LICENSE`, and `.gitignore`.
  - Semantic Light/Dark color resources, font-scale typography, externalized `zh_CN` string tables (`$r('app.string.*')`, zero hardcoded copy), reserved `TranslationProvider` interface in `common_core`, `BreakpointManager` + split-ready `Navigation`/`NavPathStack` shell, first-launch **Unofficial Client Disclaimer**, and Settings → About shell.
- **M1.2 — PKU IAAA WebView Login, Networking, Politeness, Storage & Tested Adapters**
  - `@kit.RemoteCommunicationKit` (`rcp`) `BbsHttpClient` (cookie-bearing, allowlisted) + `UnauthenticatedHttpClient` (cookie-free), `AuthExpiryInterceptor`, rate limiter + concurrency semaphore + retry/backoff, redacted `SafeLogger`.
  - Mandatory `LoginWebViewPage` (PKU IAAA allowlist), `SessionCookieManager`, session persistence, and complete Sign Out cookie wipe.
  - `@kit.ArkData` (`preferences` + `relationalStore` RDB) + `@kit.CoreFileKit` disk cache + `@kit.AssetStoreKit` wrapper.
  - Concrete `BbsDataSource` implementations + offline Hypium unit tests passing against Phase 0 redacted fixtures.
- **M1.3 — Top Ten & Board Browsing**
  - Top Ten home screen with cached render, pull-to-refresh cooldown, and rank/board navigation.
  - Board Directory (zones/categories + instant local filter) and paginated Board Thread List (pinned badges, pull-to-refresh, load more, empty/error states).
- **M1.4 — Thread Reading, Replies, Media & Local Favorites**
  - Thread Detail & paginated Replies (`LazyForEach`), floor numbers, OP badge, quote blocks, "OP Only" filter, inline image loading + zoomable viewer, "Open in Browser" fallback.
  - Local Favorite Boards & Bookmarked Threads persisted in RDB with dedicated Favorites screen.
- **M1.5 — Search, Settings, Accessibility & MVP Hardening**
  - Board + remote Thread Search, complete Settings (Account/Session, Theme, Font Size, Image Load Policy, Cache Clear, MIT License / Unofficial Disclaimer), offline detection banner.
  - WCAG AA contrast, Screen Reader labels, `48vp` touch targets, memory/scroll profiling on DevEco Emulator, and MVP Acceptance Criteria sign-off.

### Exit Criteria
- [x] All Phase 1 Read-Only MVP requirements (`FR-01`–`FR-10`) implemented and verified on DevEco Studio `Mate 90 Pro` Emulator (`v1.0.0-mvp`); physical-device QA runbook ready at `docs/REAL_DEVICE_QA.md`.
- [x] Zero plaintext password code paths; security/privacy checklist verified (PKU IAAA WebView only, host-scoped cookies, cookie-free external images, redacted logs, clean logout).
- [x] All offline parser, tree-builder, LRU cache, rate-limiter, cookie-filter, and string-parity checks pass.
- [x] Zero hardcoded UI copy (`169` `$r('app.string.*')` keys synced identically in `base` and `zh_CN`); Light/Dark themes and Small–XL font scales wired cleanly.
- [x] `DEVLOG.md` updated for every M1.x milestone.

### Risks
- Complex legacy BBS post formatting (nested quotes, mixed attachments, special encodings)—mitigated by fixture coverage and "Open in Browser" fallback.
- Image-heavy threads causing Emulator/device memory pressure—mitigated by downsampling and bounded LRU caches.
- Upstream HTML/JSON drift during development—mitigated by adapter isolation.

---

## Phase 2: Auth Hardening, Posting/Replying & Notifications (P1)

### Goals
- Safely introduce authenticated write capabilities (posting and replying) after read-only stability is proven.
- Add server-side favorites sync and foreground notifications/mail checking if verified feasible.

### Small Milestones & Deliverables
- **M2.0 — Write-Path & Notification Feasibility Spike (`docs/spikes/03-write-and-notifications-spike.md`)**
  - Verify CSRF/token requirements, post/reply payload format, board posting permissions, rate limits, attachment upload rules, server favorite board sync, and unread notification/mail endpoints (`[Needs Verification]`).
- **M2.1 — Auth Lifecycle Hardening**
  - Seamless in-context PKU IAAA WebView re-authentication on session expiry without losing reading or compose draft state; read-only account profile summary.
- **M2.2 — Compose Thread & Reply Flows**
  - Reply to thread/specific floor with formatted quote preview; create new thread in permitted boards.
  - Local draft auto-save (RDB), explicit preview/confirm, **0 automatic retries on POST** to prevent duplicate posts, optional image upload (`[Needs Verification]`).
- **M2.3 — Server Favorites Sync & In-App Notifications / Mail**
  - Sync/import PKU BBS server favorite boards (收藏夹) alongside local favorites (`[Needs Verification]`).
  - Polite foreground / pull-to-refresh check for unread replies, @mentions, or station mail (站内信) (`[Needs Verification]`).

### Exit Criteria
- [x] M2.0/M2.0b spike report verifies write endpoints, `PostForm` JSON schemas, and `x-csrf-token` handling before write UI ships (`docs/spikes/03-write-and-notifications-spike.md`).
- [x] Compose/reply flows implemented with RDB draft recovery, explicit preview/confirm, `0` duplicate-post retries, and graceful session-expiry handling (live publish test reserved for user).
- [x] Server favorites sync (`GET /favorites` + `POST /api/boards/<slug>/favorite`) and notifications viewer (`GET /notifications` + unread badge) implemented and read-verified live.

### Risks
- Stricter anti-spam / CAPTCHA / rate-limit enforcement on write endpoints compared to read endpoints.
- Accidental duplicate posts or encoding bugs—mitigated by preview confirmation, 0 auto-retries on POST, and verifying on a designated test board (`[Needs Verification]`).
- True background push notifications are infeasible without a custom backend server (Non-Goal)—limited to polite foreground checks.

---

## Phase 3: Multilingual & Translation, Offline Cache, Pad / 2-in-1 / PC Adaptation & Service Cards (P2)

### Goals
- Expand to multilingual users (`en_US`, `ko_KR`, `ja_JP` + pluggable content translation) on top of the MVP i18n/translation ports.
- Expand across the full native HarmonyOS multi-device ecosystem (**Pad, 2-in-1, HarmonyOS PC**) using the MVP `BreakpointManager` and split-ready `Navigation` ports, plus offline reading packs and Service Cards.

### Small Milestones & Deliverables
- **M3.1 — Multilingual UI (`en`/`ko`/`ja`) & Content Translation Module**
  - Add `en_US`, `ko_KR`, and `ja_JP` string tables + in-app language switcher (`@kit.LocalizationKit`).
  - Implement `commons/common_translation` fulfilling `TranslationProvider` from `common_core` (selected provider strategy + RDB translation cache + `UnauthenticatedHttpClient` zero-cookie isolation + `@kit.AssetStoreKit` key storage if needed + "Show Original" toggle).
- **M3.2 — Enhanced Offline Reading & Power-Reader Features**
  - Explicit "Save Thread Offline" (text + optional images in RDB/disk), full reading history with last-read floor resume, jump-to-floor navigator, image save/share, deep links for `bbs.pku.edu.cn`, and optional ANSI art rendering (`[Needs Verification]`).
- **M3.3 — HarmonyOS Pad, 2-in-1 & PC Adaptation**
  - Enable `tablet` and `2in1` in `module.json5` `deviceTypes`.
  - Activate `NavigationMode.Split` Master-Detail panes across `md`/`lg`/`xl` breakpoints (Board List + Thread Detail, Top Ten + Thread Detail, side-rail navigation on PC/2-in-1).
  - Add desktop-class ergonomics: keyboard shortcuts (refresh, next/prev page, search, back), mouse hover states, trackpad/wheel smooth scrolling, and responsive multi-window resizing without state loss.
  - Promote `common_ui` to HSP when sharing across extension modules.
- **M3.4 — HarmonyOS Service Cards (`@kit.FormKit`)**
  - Add `FormExtensionAbility` desktop card displaying a Top Ten snapshot (read from shared local cached snapshot written by the app—avoiding duplicate auth/scraping inside the card process) with deep-link launch into `EntryAbility`.
- **M3.5 — Rich Markdown-to-BBS-HTML Composer & Media Attachments**
  - Add a formatting toolbar and Markdown→BBS-HTML AST/serializer in `ComposePage` supporting bold, italic, underline, text/background colors, blockquotes, code blocks, LaTeX/math formulas (`TeX`/`Σ`), and live preview.
  - Integrate inline image uploads via `POST /api/attachments` (`FormData`, respecting verified `20 MB` / `4096 px` limits) while keeping `0` automatic retries on write submission.
- **M3.6 — Rich HTML + Offline KaTeX, Edit/Delete, Option A Tools Menu & Release Polish (`v1.0.0`)**
  - Bundled offline MIT `katex@0.16.21` (`546 KB`, zero external CDN) + `BbsHtmlToBlocks.ets` (TipTap HTML, ANSI colors, `hljs`-cleaned code blocks, XSS-whitelisted pre-rendered KaTeX HTML) + `KaTeXFormulaView.ets` / `RichBlocksView.ets`.
  - Added author-only **Edit / Delete** controls on `FloorActionWheelOverlay`, raw-source `GET /api/content/posts/<postId>` edit flow, and `POST /api/posts/<id>/delete` with confirmation (`0` auto-retries).
  - Replaced thread header utility capsules with Option A top-right `···` frosted-glass popover, switched thread reading to continuous scroll default + pull-to-refresh, removed persistent unofficial banners from reading screens, broadened Tree-mode quote stripping, wired native notification routing (`POST /api/notifications/<id>/open`), and fixed `Set-Cookie` rolling session sync + remember-me IAAA shortcut.
  - Published `v1.0.0` README, `docs/INSTALL.md`, and GitHub Release.

### Exit Criteria
- [x] EN/KO/JA UI switching and content translation work cleanly without layout clipping or BBS cookie leakage.
- [x] Saved offline threads open cleanly in Airplane Mode with zero network calls.
- [x] Split-pane layouts, side rail, Dark-Mode split placeholder, and keyboard/pointer ergonomics verified on `Mate X8` unfolded (`2340×2424`, `MD`) and phone (`5MT0226127005615`).
- [x] Top Ten Service Card (`EntryFormAbility` + `TopTenCard.ets`, `2*4` & `4*4`, Light/Dark adaptive, snapshot-backed, deep-link routing, logout wipe) implemented and verified on phone.
- [x] Rich Markdown-to-BBS-HTML composer, media attachment upload (`POST /api/attachments`), Edit/Delete own posts, and offline KaTeX formula rendering verified live on physical phone (`5MT0226127005615`).
- [x] Static release audit (`verify_mvp_release.js`: `0` secrets, `0` password inputs, `0` hardcoded Chinese, `391` keys across `5` locales) and all unit tests pass.

### Post-v1.0.0 Future Ideas (Optional)
- Dedicated `tablet_x86` / `pc_all_x86` emulator & hardware QA when those SDK images/devices are available.
- Official consultation with PKU BBS maintainers and potential AppGallery readiness audit.

### Risks
- `FormExtensionAbility` runs in a tight memory/lifecycle sandbox and cannot run interactive PKU IAAA WebView login—mitigated by reading the app's own cached Top Ten snapshot and showing a clean "Open app to refresh" state when stale/signed out.
- Multi-window resizing on HarmonyOS PC / 2-in-1 / foldables can reset list scroll state unless ViewModel state is hoisted cleanly above responsive layout containers.
