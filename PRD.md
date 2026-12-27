# Product Requirements Document (PRD): PKUBBS for HarmonyOS

> **Status:** v1.0 — Approved (2026-12-26)  
> **Last Updated:** 2026-12-26  
> **Bundle Name:** `io.github.vdmont.pkubbs_unofficial`  
> **License:** MIT (Open Source)  
> **Target Platform:** Native HarmonyOS (`6.0.0(20)`+ minimum; compiled on installed DevEco Studio `26.0.1.450` / `HarmonyOS 26.0.1` API 26 SDK / Hvigor `6.26.22` — ArkTS, ArkUI, Stage Model)  
> **Upstream Service:** Peking University BBS (`https://bbs.pku.edu.cn`, authenticated via PKU IAAA Unified Identity Verification)  
> **Unofficial Notice:** This project is an **independent, unofficial, open-source third-party client**. It is **not affiliated with, endorsed by, or maintained by Peking University or PKU BBS**.

---

## 1. Project Summary and Positioning

**PKUBBS for HarmonyOS** (`io.github.vdmont.pkubbs_unofficial`) is an unofficial, MIT-licensed native HarmonyOS client for reading Peking University's campus bulletin board system (`bbs.pku.edu.cn`).

### Product Positioning
- **Native HarmonyOS 6.0+ Experience:** Built natively with ArkTS, ArkUI, and the Stage model for smooth scrolling, responsive gestures, system dark mode, and dynamic typography—phone-first in MVP with clean architectural ports reserved for HarmonyOS Pad, 2-in-1, and PC later.
- **Read-First & Politeness-First:** Prioritizes fast, comfortable reading with conservative request rates, local caching, and full respect for PKU BBS rules and rate limits. Posting/replying stays P1 (Phase 2).
- **Privacy & Zero-Password-Handling:** Because guests cannot read content on PKU BBS and login goes through PKU's IAAA unified identity verification, authentication uses an embedded ArkWeb WebView loading the official PKU BBS / PKU IAAA login flow with Cookie-based session management. The app never renders native password fields, never intercepts keystrokes, and never reads, logs, or stores plaintext passwords.
- **Chinese-First MVP with Clean i18n Architecture:** MVP ships Simplified Chinese (`zh_CN`) UI and native BBS content while strictly externalizing all UI strings (`$r('app.string.*')`) and reserving a clean `TranslationProvider` port so English, Korean, Japanese UI and content translation plug in seamlessly in later phases without touching core features.
- **Open-Source & Transparently Unofficial:** Developed openly under the MIT License with prominent unofficial disclaimers at first launch, in Settings/About, and in documentation. Potential future AppGallery distribution would only follow explicit alignment/consultation with PKU officially.

---

## 2. Target Users and Core User Scenarios

### Target Users
1. **Current PKU Students & Faculty** using native HarmonyOS smartphones (and later HarmonyOS Pad / 2-in-1 / PC) who have PKU IAAA accounts and browse campus announcements, course reviews, club notices, secondhand trading, and daily discussions.
2. **PKU Alumni with Active BBS Accounts** staying connected to campus discussions from arbitrary off-campus networks (home Wi-Fi, mobile data).
3. **Future Multilingual Users (P1/P2):** International students and non-Chinese-primary PKU members once English, Korean, and Japanese UI + pluggable content translation are added on top of the MVP i18n architecture.

*(Note: Unauthenticated guests cannot read content on PKU BBS, confirmed by user; exact unauthenticated landing/error behavior will be documented in Phase 0.)*

### Core User Scenarios
- **One-Time Safe Sign-In:** Acknowledge the Unofficial Client disclaimer, sign in once via the official PKU BBS / PKU IAAA WebView, and maintain a persistent Cookie session across app restarts without ever giving the app a password.
- **Quick Commute Skimming:** Open the app, scan today's Top Ten hot topics (十大热门话题), tap into a thread, and skim top replies in seconds.
- **Board Following:** Jump straight to favorite boards (campus life, academics, marketplace, sports) and page through recent or pinned threads.
- **Deep Thread Reading:** Read long multi-page discussions comfortably with adjustable font sizes, dark mode, clear quote nesting, inline images/attachments, and "OP only" (只看楼主) filtering.
- **Targeted Lookup:** Search for a specific board, course discussion, or historical thread.
- **Weak-Network / Offline Reading:** Continue reading cached Top Ten lists, recently opened threads, and saved local bookmarks while in elevators, subways, or patchy Wi-Fi.

---

## 3. Goals and Non-Goals

### Goals
1. Deliver a clean, fast, crash-free **read-only MVP** (with mandatory read-only WebView login via PKU IAAA) targeting HarmonyOS `6.0.0(20)`+ (verified first on DevEco Studio Emulator, then on physical HarmonyOS phone).
2. Establish a verified, ethical, and maintainable integration with `bbs.pku.edu.cn` through a disciplined Phase 0 discovery spike (never guessing or fabricating APIs).
3. Protect user credentials strictly via WebView login + Cookie management with zero plaintext password handling and zero host browser cookie extraction.
4. Keep MVP focused on **Simplified Chinese (`zh_CN`) UI & content** while enforcing clean **i18n string externalization** and a reserved **`TranslationProvider` interface** so English, Korean, Japanese UI and content translation plug in cleanly in later phases.
5. Design a modular, responsive Stage-model architecture on phone first while preserving clean ports for **HarmonyOS Pad / 2-in-1 / PC** and **Service Cards** in later phases.
6. Uphold clear unofficial branding, MIT open-source hygiene, privacy transparency, accessibility, dark mode, and readable typography from MVP onward.

### Non-Goals
- **No Official Affiliation:** Will not impersonate an official PKU or PKU BBS app or reuse protected official trademarks/logos without permission.
- **No Plaintext Credential Handling:** Will not build native username/password login forms, inject JS to capture IAAA passwords, or read host PC browser cookie stores.
- **No Third-Party Backend Proxy / Scraper Service:** The client communicates directly from the user's device to `bbs.pku.edu.cn` (and PKU IAAA during login); no custom developer backend proxies BBS traffic or stores user cookies.
- **No Access-Control or Rate-Limit Bypass:** Will not bypass login walls, CAPTCHAs, MFA, or anti-abuse limits.
- **No Specific Translation Vendor in MVP:** MVP establishes clean i18n and translation port abstractions without coupling to or shipping any third-party translation service yet.
- **No Telnet / SSH Terminal Emulation in MVP:** Focuses on web/HTTPS access to `bbs.pku.edu.cn`.
- **No Other Campus Platforms:** Does not integrate PKU Tree Hole or unrelated forums.
- **No Ads or Tracking Telemetry:** No advertising SDKs, behavioral tracking, or silent third-party analytics.

---

## 4. Feature Scope (MVP / P1 / P2)

### Scope Rationale
- **Mandatory Read-Only WebView Login in MVP (P0):** Guests cannot read PKU BBS content and authentication goes through PKU IAAA unified identity verification. WebView login + Cookie sync is therefore essential in MVP for reading, while **all write actions (posting, replying, editing, deleting)** remain strictly **P1 (Phase 2)** to avoid CSRF, duplicate-post, and account-safety risks during initial stabilization.
- **Chinese-Only MVP with Future-Proof i18n & Translation Ports:** Shipping Simplified Chinese (`zh_CN`) UI & native content in MVP keeps initial scope tight and verifiable, while externalizing all strings (`$r('app.string.*')`) and reserving the `TranslationProvider` contract ensures EN/KO/JA UI and content translation require zero structural refactoring later.
- **Phone-First with Multi-Device Ports:** MVP ships phone layouts while embedding HarmonyOS responsive breakpoint utilities and split-capable `Navigation` containers so Pad / 2-in-1 / PC layouts plug in cleanly in Phase 3.

| Priority / Phase | Feature Area | Scope |
| :--- | :--- | :--- |
| **MVP (P0 — Phase 1)** | Unofficial Onboarding & Disclaimer | Clear first-launch notice requiring acknowledgment + persistent "Unofficial Client" notice in Settings/About |
| **MVP (P0 — Phase 1)** | Read-Only WebView Login (PKU IAAA) | Mandatory sign-in gate via embedded ArkWeb loading `bbs.pku.edu.cn` / PKU IAAA; Cookie sync to `rcp`; persistent session across restarts; session status & full Cookie wipe on Sign Out |
| **MVP (P0 — Phase 1)** | Top Ten (十大热门话题) | Fetch, display, pull-to-refresh, and open threads from Top Ten (`[Needs Verification: endpoint/HTML schema]`) |
| **MVP (P0 — Phase 1)** | Board Directory & Zones | Browse board categories/zones, view board metadata, instant local board filter, open board thread list (`[Needs Verification]`) |
| **MVP (P0 — Phase 1)** | Board Thread List | Paginated thread list, pinned/digest indicators, metadata (title, author, reply count, last updated) |
| **MVP (P0 — Phase 1)** | Thread Detail & Replies | Read OP + paginated/load-more replies, floor numbers, quote formatting, image/attachment preview, "OP Only" filter, "Open in Browser" fallback |
| **MVP (P0 — Phase 1)** | Basic Search | Board search + thread/post search (`[Needs Verification: exact endpoints, filters, rate limits]`) |
| **MVP (P0 — Phase 1)** | Local Favorites | Locally persisted favorite boards and bookmarked threads (stored on-device in ArkData RDB; zero server writes in MVP) |
| **MVP (P0 — Phase 1)** | Chinese UI + i18n / Translation Scaffolding | Simplified Chinese (`zh_CN`) UI & content; zero hardcoded UI strings (`$r('app.string.*')`); `@kit.LocalizationKit` language plumbing & `TranslationProvider` port reserved for later phases |
| **MVP (P0 — Phase 1)** | Settings & Reading Comfort | Theme (`System`/`Light`/`Dark`), Font Size scale, Image load policy, Cache clear, Account/Cookie controls, MIT License & Unofficial Disclaimer |
| **MVP (P0 — Phase 1)** | Multi-Device Architecture Hooks | Responsive `BreakpointManager`, `Navigation`/`NavPathStack` split-ready structure, fluid layouts (phone UI first; Pad/2-in-1/PC ready) |
| **MVP (P0 — Phase 1)** | Offline & Error Resilience | Offline detection banner, cached read viewing of recent lists/threads/favorites, session-expiry recovery prompt, friendly retry & rate-limit feedback |
| **P1 (Phase 2)** | Auth Lifecycle Hardening | Seamless in-context WebView re-authentication on session expiry without losing reading/draft state; read-only account summary |
| **P1 (Phase 2)** | Posting & Replying | Create new thread, reply to thread/specific floor with quote, draft auto-save, attachment/image upload (`[Needs Verification]`), preview & confirmation, 0 auto-retries on POST |
| **P1 (Phase 2)** | Post Management | Edit/delete own post where permitted by board rules (`[Needs Verification]`) |
| **P1 (Phase 2)** | Server-Side Favorites Sync | Read & sync PKU BBS server favorite boards (收藏夹) (`[Needs Verification]`) |
| **P1 (Phase 2)** | In-App Notifications / Mail | Check unread reply/mention notifications and station mail (站内信) on foreground/pull (`[Needs Verification]`) |
| **P1 / P2** | Multilingual UI & Content Translation | Add English (`en_US`), Korean (`ko_KR`), and Japanese (`ja_JP`) UI string tables + pluggable content translation providers (RDB translation cache, opt-in toggle, cookie-isolated client) |
| **P2 (Phase 3)** | Enhanced Offline Cache | Explicit "Save thread for offline reading", configurable cache retention, reading history with last-read floor resume |
| **P2 (Phase 3)** | HarmonyOS Pad, 2-in-1 & PC Adaptation | Enable `tablet` and `2in1` deviceTypes; `NavigationMode.Split` master-detail panes; keyboard shortcuts, mouse hover/wheel, multi-window resizing |
| **P2 (Phase 3)** | HarmonyOS Service Cards | Home-screen `FormExtensionAbility` Top Ten card (reading app-cached snapshot safely, zero background scraping) |
| **P2 (Phase 3)** | Power-Reader Polish | Jump-to-floor, ANSI color/art rendering (`[Needs Verification]`), image save/share, deep link handling for `bbs.pku.edu.cn` URLs |
| **P2 (Phase 3)** | Rich Markdown-to-BBS-HTML Composer | Formatting toolbar & Markdown→BBS-HTML interpreter supporting bold, italic, underline, text/background colors, blockquotes, code blocks, LaTeX/math formulas (`TeX`/`Σ`), and inline image uploads (`POST /api/attachments`), modeled on PKU BBS's web rich editor |

---

## 5. Key User Flows

### 5.1 Login Flow (PKU IAAA WebView + Cookie Management)
1. On first launch, user acknowledges the **Unofficial Client Disclaimer**.
2. Because guests cannot read PKU BBS content, an unauthenticated user lands on a clean **Welcome / Sign In** screen explaining that sign-in uses the official PKU BBS / PKU IAAA web login directly and the app never sees or stores passwords.
3. User taps **Sign In** → app opens a scoped ArkWeb (`Web`) view loading `https://bbs.pku.edu.cn` (redirecting through verified PKU IAAA host `iaaa.pku.edu.cn`).
4. User completes PKU IAAA unified identity authentication (including any MFA/CAPTCHA natively inside WebView).
5. App detects authenticated redirect back to `https://bbs.pku.edu.cn/home` (verified in M0.1), extracts cookies (`PHPSESSID`, `_Host-bbs_session`) via `WebCookieManager.fetchCookieSync('https://bbs.pku.edu.cn')` on the UI thread, syncs to the `rcp` session cookie store, calls `saveCookieAsync()`, and navigates to **Top Ten**.
6. **Error / Edge Paths:**
   - User cancels → remains on Welcome/Sign In screen cleanly.
   - Network failure → diagnostic retry banner.
   - Session expires during browsing (`401` / login redirect) → preserves current reading context, clears stale session flag, and presents a one-tap **Re-authenticate via WebView** prompt.
7. **Logout:** Settings → **Sign Out** → confirmation dialog → clears ArkWeb cookies (`clearAllCookiesSync` + `saveCookieAsync`), clears in-memory cookie jar, clears any `AssetStoreKit` session mirror, purges user-private cached content, and returns to the Sign In screen.

### 5.2 Browse Top Ten Flow
1. Authenticated user lands on **Top Ten (十大热门话题)**.
2. Cached Top Ten renders immediately (if available) while a throttled refresh fetches latest entries.
3. Each item shows rank, thread title, board name, author (`[Needs Verification]`), and heat/reply indicator.
4. User pulls to refresh (subject to minimum cooldown), taps a thread to enter **View Thread**, or taps the board chip to open **Browse Boards**.

### 5.3 Browse Boards Flow
1. User switches to the **Boards** tab.
2. User switches between **Local Favorites** and **All Zones / Directory** (`[Needs Verification: zone hierarchy]`).
3. User filters boards instantly via local keyword search or expands a zone to select a board.
4. Selecting a board opens the **Board Thread List** with board metadata, favorite toggle, pinned thread badges, pull-to-refresh, and pagination.

### 5.4 View Thread Flow
1. User taps any thread from Top Ten, Board List, Search, or Favorites.
2. **Thread Detail** renders header (board link, title, bookmark toggle, font-size quick toggle, "Open in Browser" menu) and Original Post (1F): author, timestamp, body, quotes, and inline images/attachments (`[Needs Verification]`).
3. Tapping an image opens a zoomable full-screen image viewer.
4. On parse failure or unsupported markup, app displays a non-destructive banner with **Open Original Web Page**.

### 5.5 View Replies Flow
1. Replies render below the OP by floor (2F, 3F, …) via `LazyForEach` with paginated loading.
2. Each floor displays floor number, author, timestamp, OP badge, collapsible quote block, body text, and attachments.
3. User can toggle **OP Only (只看楼主)** (client-side on loaded pages, or server-side if supported `[Needs Verification]`).
4. Local scroll/last-read floor restore remembers position when returning to a thread.

### 5.6 Search Flow
1. User opens **Search** from top bar or dedicated tab.
2. User picks scope: **Boards** (instant local filter over cached board directory) or **Threads/Posts** (`[Needs Verification: exact search endpoints, filters, rate limits]`).
3. Queries are debounced and rate-limited; results paginate cleanly with empty-state and error-state guidance.

### 5.7 Favorites Flow
1. **MVP (Local-Only):** Tapping Star/Bookmark on a Board or Thread toggles local persistence in ArkData RDB immediately; dedicated **Favorites** view manages Favorite Boards and Bookmarked Threads.
2. **P1 (Server Sync — `[Needs Verification]`):** Option to read/sync PKU BBS server favorite boards (收藏夹) cleanly alongside local favorites.

### 5.8 Settings Flow
- **Account & Session:** Signed-in status/handle (`[Needs Verification]`), Re-login, Sign Out & Clear Cookies.
- **Appearance & Reading:** Theme (`Follow System` / `Light` / `Dark`), Font Size (`Small` / `Default` / `Large` / `Extra Large`), Image Auto-Load (`Always` / `Wi-Fi Only` / `Manual`).
- **Storage & Cache:** Cache breakdown (metadata, images) and Clear Cache controls.
- **About & Legal:** Prominent **Unofficial Client Disclaimer**, Privacy Summary, App Version, MIT License & Open-Source Notices, Repository/Issue Tracker link. *(Language selector & Translation provider settings plug into Settings in P1/P2.)*

---

## 6. Functional Requirements

| ID | Priority | Requirement | Verification Status |
| :--- | :--- | :--- | :--- |
| **FR-01** | MVP | Display an explicit, unmissable **Unofficial Client Disclaimer** on first launch (requiring acknowledgment) and permanently in Settings → About. | **Implemented & Verified** (`DisclaimerView`, `UnofficialBanner`, `SettingsView`) |
| **FR-02** | MVP | Provide mandatory read-only **PKU IAAA WebView Login**, Cookie sync to `rcp`, persistent session across restart, session-expiry recovery prompt, and complete Cookie/session wipe on Sign Out. | **Implemented & Verified** (`bbs.pku.edu.cn`, `iaaa.pku.edu.cn`; `PHPSESSID`, `_Host-bbs_session`; cold-start verify & logout wipe PASS) |
| **FR-03** | MVP | Fetch and display Top Ten hot topics with pull-to-refresh, rank, title, board, and navigation to thread/board. | **Implemented & Verified** (`HomeFeedParser`, `TopTenView`, startup prefetch hand-off) |
| **FR-04** | MVP | Fetch and browse the board directory by zone/category with instant local filtering by board name/ID. | **Implemented & Verified** (`BoardDirectoryParser` w/ slug fix, `BoardsView`) |
| **FR-05** | MVP | Fetch and paginate a board's thread list showing pinned status, title, author, timestamp, and reply count. | **Implemented & Verified** (`BoardThreadListParser`, `BoardThreadsPage`, L1/L2 SWR cache) |
| **FR-06** | MVP | Render thread OP and paginated replies with floor numbers, timestamps, quotes, links, images/attachments, "OP Only" filter, and "Open in Browser" fallback. | **Implemented & Verified** (`ThreadDetailParser`, `ThreadDetailPageView`, `AuthenticatedImageView`, `WebFallbackPage`) |
| **FR-07** | MVP | Support local board search and remote thread search with rate-limit-safe debouncing and clear empty/error states. | **Implemented (Local + Scoped Web Bridge)** (`SearchPage`: instant boards + offline cached/favorite threads + scoped WebView search bridge logging masked `[M02-SEARCH]` route) |
| **FR-08** | MVP | Provide local Favorite Boards and Bookmarked Threads persisted on device in ArkData RDB. | **Implemented & Verified** (`FavoritesStore`, `FavoritesView`, zero server writes) |
| **FR-09** | MVP | Provide Settings for Theme (`System`/`Light`/`Dark`), Font Size scale, Image loading policy, Cache clear, Account/Cookie controls, and MIT License / Privacy / Unofficial Disclaimer info. | **Implemented & Verified** (`SettingsView`, `ImageLoadPolicy`, `ReadCacheStore` clear) |
| **FR-10** | MVP | Externalize all Simplified Chinese UI strings into HarmonyOS string resources (`$r('app.string.*')`, zero hardcoded copy) and reserve a `TranslationProvider` interface boundary in `common_core` for later multilingual/translation development. | **Implemented & Verified** (`161` matching `base`/`zh_CN` keys, `0` hardcoded Chinese, `NoOpTranslationProvider`) |
| **FR-11** | P1 | Support creating threads, replying to floors with quotes, draft auto-save, attachment upload (if feasible), server favorites sync, and unread notifications/mail check. | `[Needs Verification: write endpoints, CSRF, upload limits, mail API]` |
| **FR-12** | P1 / P2 | Add English (`en_US`), Korean (`ko_KR`), and Japanese (`ja_JP`) UI localizations + pluggable content translation providers with local RDB cache and cookie isolation. | Deferred to later dev (ports ready in MVP) |
| **FR-13** | P2 | Provide persistent offline thread saving, HarmonyOS Pad / 2-in-1 / PC adaptive split-pane + keyboard/mouse support, HarmonyOS Service Cards, and power-reader polish (ANSI art, jump-to-floor, deep links). | Ready (architecture ports in MVP) |
| **FR-14** | P2 | Provide a rich Markdown-to-BBS-HTML composer with formatting toolbar supporting bold, italic, underline, text/background colors, blockquotes, code blocks, LaTeX/math formulas (`TeX`/`Σ`), and inline image uploads (`POST /api/attachments`). | Planned for Phase 3 (deferred from M2.2) |

---

## 7. Non-Functional Requirements (NFRs)

### 7.1 Performance
- **Cold Start:** App reaches interactive first frame (Sign In screen or cached Top Ten) in `< 1.5s` on HarmonyOS 6.0+ devices / Emulator baseline.
- **List Scrolling:** Smooth native frame-rate scrolling in thread lists and 100+ reply threads via ArkUI `LazyForEach`.
- **Off-Main-Thread Parsing:** HTML/JSON parsing runs off the UI thread via `@kit.ArkTS` `TaskPool`.
- **Memory Discipline:** Downsampled image decoding and bounded caches prevent OOM on image-heavy threads.

### 7.2 Caching
- **Multi-Tier Cache:** L1 memory LRU, L2 structured RDB (`@kit.ArkData` `relationalStore`) for favorites/history/recent threads, L3 file disk cache (`@kit.CoreFileKit` `cacheDir`) for images.
- **Conservative TTLs & Politeness:** Default cache freshness (Top Ten 2–5 min, Board Directory 24 h, Thread pages 1–3 min) with pull-to-refresh cooldown.
- **Bounded Eviction:** Default `150 MB` disk cache cap with LRU cleanup and manual one-tap clear in Settings.

### 7.3 Privacy
- **Zero Plaintext Passwords:** Strictly prohibits collecting, reading, transmitting, logging, or storing user passwords (including PKU IAAA credentials).
- **Zero Host Browser Cookie Extraction:** Never accesses external desktop/browser cookie databases; all sessions originate exclusively from the user's explicit in-app WebView sign-in.
- **Direct-to-Origin BBS Traffic:** BBS requests go directly to `https://bbs.pku.edu.cn`; login navigates strictly within allowlisted PKU BBS / PKU IAAA domains.
- **Cookie Isolation:** PKU BBS cookies are attached **only** to verified `bbs.pku.edu.cn` HTTPS requests—never sent to external image hosts, outbound links, or future translation providers.
- **Zero Telemetry & Clean Logout:** No tracking SDKs; signing out wipes all WebView cookies, HTTP cookie stores, and user-private caches.

### 7.4 Compliance & Ethics
- **Unofficial Identity:** Prominently labeled as an unofficial, MIT-licensed open-source third-party client not affiliated with Peking University or PKU BBS.
- **Trademark Hygiene:** Avoids official PKU / PKU BBS emblems, logos, or deceptive official bundle/display names (`io.github.vdmont.pkubbs_unofficial`).
- **Site Rules & Rate Limits:** Respects `bbs.pku.edu.cn` rules, concurrency caps, and `429` / `Retry-After` signals; zero background scraping.
- **Open-Source & Future AppGallery Readiness:** Keeps minimal permissions (`ohos.permission.INTERNET`, `ohos.permission.GET_NETWORK_INFO`), MIT `LICENSE`, privacy summary, and backup exclusions ready if official consultation & AppGallery release are pursued later.

### 7.5 Offline Behavior
- Connectivity monitoring via `@kit.NetworkKit` (`connection`) with non-intrusive offline banner.
- Full offline reading of cached Top Ten, board directory, recently viewed threads, and local Favorites.
- Graceful offline empty/retry states for uncached requests.

### 7.6 Accessibility
- Descriptive `accessibilityText` / `accessibilityDescription` on interactive controls and metadata (externalized via `$r('app.string.*')`).
- Logical Screen Reader traversal order, minimum `48vp × 48vp` touch targets, WCAG 2.1 AA contrast (`4.5:1` text / `3:1` UI) in Light & Dark modes, and non-color-only state cues.

### 7.7 Dark Mode
- `Follow System` (default), `Light`, and `Dark` via HarmonyOS semantic color resources (`base/element/color.json` & `dark/element/color.json`), zero hardcoded hex colors, and dark-mode alignment on ArkWeb views where supported.

### 7.8 Font Size & Multi-Device Typography
- In-app reading font scale presets (`Small`, `Default`, `Large`, `Extra Large`) respecting HarmonyOS system `fp` scaling without clipping.
- Responsive width-aware reading measure (capped line width on wide screens when Pad/2-in-1/PC support is enabled in Phase 3).

---

## 8. High-Level Technical Approach

- **SDK & Stack:** Native HarmonyOS (`compatibleSdkVersion: 6.0.0(20)`, compiled on installed `DevEco Studio 26.0.1.450` / `HarmonyOS 26.0.1` API 26 SDK / Hvigor `6.26.22`), `bundleName: io.github.vdmont.pkubbs_unofficial`, ArkTS strict mode, ArkUI declarative UI, Stage Model (`UIAbility`, `Navigation` + `NavPathStack`).
- **Modular Architecture:** Thin `entry` HAP + layered foundation HARs (`common_core`, `common_network`, `common_storage`, `common_ui`) + `data/bbs_datasource` + feature HARs (`auth`, `home`, `board`, `thread`, `search`, `settings`).
- **Extensibility Ports Built into MVP:**
  - **Multi-Device Port:** Centralized `BreakpointManager` + split-capable `Navigation` root for Pad / 2-in-1 / PC expansion in Phase 3.
  - **i18n & Translation Port:** Externalized `$r('app.string.*')` string tables (`zh_CN` in MVP; `en_US`/`ko_KR`/`ja_JP` later) + `TranslationProvider` interface in `common_core` + separate `UnauthenticatedHttpClient` so future translation services plug in cleanly without ever touching BBS cookies.
- **Networking & Cookies:** `@kit.RemoteCommunicationKit` (`rcp`) interceptor pipeline paired with `@kit.ArkWeb` (`WebCookieManager`) for PKU IAAA WebView login cookie sync.

*(See [ARCHITECTURE.md](file:///c:/Users/Vale_de_Mont/Workspace/OpenSourceDev/PKUBBS-harmony/ARCHITECTURE.md) for full technical design.)*

---

## 9. Risks and Open Questions

### Key Risks
| Risk | Likelihood | Impact | Mitigation |
| :--- | :--- | :--- | :--- |
| **No official documented public API**; upstream endpoints/HTML change unexpectedly | High | High | Phase 0 spike; strict `BbsDataSource` adapter isolation; fixture-based unit tests; "Open in Browser" fallback |
| **PKU IAAA SSO redirect / MFA / CAPTCHA / `HttpOnly` cookie complexity** in DevEco Emulator WebView | Medium–High | High | Dedicated Phase 0 Spike M0.1 verifying end-to-end IAAA login, `WebCookieManager.fetchCookieSync()`, `rcp` cookie injection, persistence, and logout |
| **Site rate limits / anti-bot rules** block client requests | Medium | High | Concurrency cap, token-bucket limiter, aggressive read caching, polite headers, zero background polling |
| **ArkTS strict-mode incompatibility** with Node-based HTML parsers (`cheerio`) | High | Medium | Prefer structured JSON XHR endpoints if verified; otherwise build a lightweight pure-ArkTS parser running on `TaskPool` |
| **No built-in general text-translation Kit in HarmonyOS 26.0.1 SDK** *(Verified; impacts P1/P2)* | Confirmed | Low (deferred) | Kept out of MVP; reserved clean `TranslationProvider` port in `common_core` for pluggable providers in later development |

### Open Questions (Technical Phase 0 Spikes Only — All User Product Decisions Resolved)
1. **OQ-01 (M0.1 Verified, Expiry Signature Pending M0.2 Probe #4):** PKU IAAA hosts (`bbs.pku.edu.cn`, `iaaa.pku.edu.cn`), landing URL (`https://bbs.pku.edu.cn/home`), cookies (`PHPSESSID`, `_Host-bbs_session`), persistence, and logout are **verified PASS** on `Mate 90 Pro` Emulator. Remaining: confirm exact unauthenticated/expired-session signature via cookie-free Probe #4.
2. **OQ-02 (Phase 0 Spike M0.2):** Exact PKU BBS authenticated read endpoints/HTML structures for Top Ten, Board Directory, Thread List, Thread Detail/Replies, Attachments, and Search?

---

## 10. Acceptance Criteria for MVP

MVP (Phase 1) is complete and ready for sign-off when **all** criteria below pass on DevEco Studio Emulator (and physical device when tested):
1. **Unofficial Positioning & Open-Source Hygiene:** First launch requires acknowledging the Unofficial Client Disclaimer; Settings → About displays unofficial status, MIT license, and privacy summary; `bundleName` is `io.github.vdmont.pkubbs_unofficial`.
2. **PKU IAAA WebView Login & Privacy Boundaries:** Users sign in strictly via official PKU BBS / PKU IAAA WebView; zero password fields or password storage exist in code; session persists across app restarts; Sign Out wipes all cookies and private caches; logs contain zero cookies or tokens.
3. **Core Read Flows Verified End-to-End:** Authenticated users can browse Top Ten, explore Board Directory, paginate Board Thread Lists, read multi-page Thread Details & Replies (with images/quotes/OP-only filter), run basic Search, and manage Local Favorites without crashes.
4. **i18n & Extensibility Architecture:** All UI strings live in HarmonyOS string resources (`$r('app.string.*')`, zero hardcoded Chinese UI text in ArkTS components); `TranslationProvider` interface is defined in `common_core`; `BreakpointManager` and split-ready `Navigation` shell are wired cleanly.
5. **Resilience & Politeness:** Concurrency caps and rate-limit backoff are enforced; offline state displays cached content and an offline banner; parse failures offer "Open in Browser".
6. **UX & Accessibility Standards:** Light/Dark/System themes, Font Size S–XL scaling, Screen Reader labels, and `48vp` touch targets pass verification.
7. **Automated Verification & Docs:** Offline Hypium unit tests pass against redacted Phase 0 fixtures (zero automated live requests to `bbs.pku.edu.cn`); `DEVLOG.md` and docs reflect delivered state.

---

## 11. Confirmed Decisions & Standing Engineering Assumptions

### Confirmed Decisions (All User Product Decisions Locked)
| ID | Decision | Source |
| :--- | :--- | :--- |
| **D-01** | Minimum target **HarmonyOS 6.0+ (`6.0.0(20)`)**, compiled on installed **DevEco Studio `26.0.1.450` / `HarmonyOS 26.0.1` (API 26) / Hvigor `6.26.22`**. | User + SDK Audit |
| **D-02** | Legal `bundleName`: **`io.github.vdmont.pkubbs_unofficial`**. | User |
| **D-03** | Open-source license: **MIT**; potential AppGallery submission only much later after official consultation with PKU. | User |
| **D-04** | **Mandatory Read-Only WebView Login (PKU IAAA)** in MVP (guests cannot read PKU BBS content); posting/replying remains P1. | User |
| **D-05** | **Arbitrary network access** (off-campus home Wi-Fi works once authenticated via PKU IAAA). | User |
| **D-06** | **MVP Language Scope:** Simplified Chinese (`zh_CN`) UI & content only, with full i18n resource structure and reserved `TranslationProvider` interface; multilingual UI (`en`/`ko`/`ja`) and concrete translation services deferred to later development. | User |
| **D-07** | **Phone-only MVP UI** (`deviceTypes: ["phone"]`) with explicit architectural ports left ready for **HarmonyOS Pad / 2-in-1 / PC** in Phase 3. | User |
| **D-08** | **DevEco Studio Emulator** first for verification; physical HarmonyOS phone testing later when available; Git already initialized; nice-to-haves (ANSI art, etc.) deferred to P2. | User |

### Standing Engineering Guardrails
| ID | Guardrail |
| :--- | :--- |
| **G-01** | All BBS traffic connects directly from device to `https://bbs.pku.edu.cn` (and PKU IAAA during login) with **no developer-operated proxy backend**. |
| **G-02** | **Zero BBS endpoints are invented**; all endpoint paths, schemas, cookie attributes, and rate limits remain `[Needs Verification]` until Phase 0 completes. |
| **G-03** | Politeness defaults: max `2–3` concurrent data requests, max `4` concurrent image fetches, backoff on `429`/`5xx`, zero automated live tests against `bbs.pku.edu.cn`. |
| **G-04** | Zero plaintext password handling and zero host browser cookie extraction (all sessions originate from explicit in-app WebView login). |
