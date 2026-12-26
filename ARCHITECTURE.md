# System Architecture Proposal — PKUBBS for HarmonyOS

> **Status:** v1.0 — Approved (2026-12-26; Pending Phase 0 Spike Verification)  
> **Last Updated:** 2026-12-26  
> **Bundle Name:** `io.github.vdmont.pkubbs_unofficial` | **License:** MIT  
> **Target Stack:** Native HarmonyOS (`compatibleSdkVersion: 6.0.0(20)`, compiled on `DevEco Studio 26.0.1.450` / `HarmonyOS 26.0.1` API 26 SDK / Hvigor `6.26.22`), ArkTS (strict mode), ArkUI, Stage Model  
> **Rule:** No PKU BBS APIs or schemas are invented in this document. All upstream URLs, response formats, cookie attributes, and rate limits are marked `[Needs Verification]` pending Phase 0 spikes.

---

## 1. Architectural Principles

1. **Strict Layering & Acyclic Dependencies:** Presentation depends on Domain/Repositories; Data Sources implement Domain interfaces; Foundation modules never depend upward.
2. **Upstream Isolation:** UI and ViewModels operate exclusively on clean, typed domain models (`ThreadSummary`, `PostFloor`, `BoardInfo`). JSON XHR vs. HTML parsing stays completely hidden behind `BbsDataSource` adapters.
3. **Zero Plaintext Credentials & Zero External Cookie Scraping:** Authentication is delegated exclusively to ArkWeb loading the official `bbs.pku.edu.cn` / PKU IAAA flow inside the app; only allowlisted session cookies cross the bridge. The app never reads host browser cookie stores.
4. **Politeness by Design:** Concurrency caps, request coalescing, rate limiting, and multi-tier caching live in `common_network` so no feature can accidentally flood `bbs.pku.edu.cn`.
5. **Phone-First, Multi-Device Ready:** Responsive breakpoint abstractions and split-capable `Navigation` are built into the MVP skeleton so expanding to HarmonyOS Pad, 2-in-1, and PC requires layout composition rather than rewriting business logic.
6. **Chinese-First MVP, Future-Proof i18n & Translation Ports:** Every UI string uses HarmonyOS resource references (`$r('app.string.*')`) from Day 1, and `common_core` reserves a clean `TranslationProvider` port + isolated `UnauthenticatedHttpClient` so EN/KO/JA UI and pluggable content translation drop in later with zero core refactoring.
7. **Offline-First Testing:** Parsers, cookie filters, rate limiters, and repositories run strictly offline against redacted fixtures.

---

## 2. App Module Structure (HarmonyOS Stage Model)

### Verified App Identity
- **`bundleName` (`AppScope/app.json5`):** `io.github.vdmont.pkubbs_unofficial` (4 dot-separated segments, 34 bytes, letters/digits/underscores only, zero hyphens, neutral unofficial naming).
- **SDK Configuration (`build-profile.json5`):** `compatibleSdkVersion: "6.0.0(20)"`, compiled against installed `HarmonyOS 26.0.1` (API 26) / Hvigor `6.26.22`.

### Module Layout
```text
PKUBBS-harmony/
├── LICENSE                           # MIT License
├── AppScope/                         # App-level resources, bundleName: io.github.vdmont.pkubbs_unofficial, app.json5
├── entry/                            # [Entry HAP] EntryAbility, BreakpointManager, Navigation/NavPathStack host, DI wiring
├── features/
│   ├── feature_auth/                 # [HAR] Unofficial Disclaimer gate, PKU IAAA WebView Login, session status UI
│   ├── feature_home/                 # [HAR] Top Ten & Home feed UI + ViewModels
│   ├── feature_board/                # [HAR] Board Directory, Zones & Board Thread List UI + ViewModels
│   ├── feature_thread/               # [HAR] Thread Detail, Replies, Image Viewer UI + ViewModels
│   ├── feature_search/               # [HAR] Board & Thread Search UI + ViewModels
│   └── feature_settings/             # [HAR] Settings (Theme, Font, Cache, Account, MIT License & Disclaimer) & Local Favorites
├── commons/
│   ├── common_ui/                    # [HAR -> HSP in Phase 3] Design tokens, Light/Dark & i18n resources, BreakpointSystem, widgets
│   ├── common_network/               # [HAR] RCP HTTP clients (BbsHttpClient + UnauthenticatedHttpClient), interceptors, rate limiter, cookie bridge
│   ├── common_storage/               # [HAR] ArkData RDB, Preferences, File cache, AssetStoreKit wrapper
│   ├── common_core/                  # [HAR] Domain models, Repository/DataSource & reserved TranslationProvider interfaces, AppError, SafeLogger, TaskPool utils
│   └── common_translation/           # [Phase 3 — Deferred] Concrete TranslationProvider adapters + RDB translation cache
├── data/
│   └── bbs_datasource/               # [HAR] Concrete PKU BBS adapters (JSON API and/or HTML parsers) + mappers
└── extensions/                       # [Phase 3]
    └── card_topten/                  # [FormExtensionAbility] Top Ten HarmonyOS Service Card (@kit.FormKit)
```

### Dependency Flow (Strictly Downward — Zero Cycles)
```text
entry (HAP)
  ├──► features/* (HAR) ──► commons/common_ui, commons/common_core
  └──► data/bbs_datasource (HAR) ──► commons/common_network, commons/common_storage, commons/common_core
                                       └──► commons/common_core
```

### Multi-Device Portability Ports (Phone → Pad / 2-in-1 / PC)
Built into `entry` and `common_ui` from MVP so Phase 3 multi-device expansion is additive:
- **`BreakpointManager`:** Listens to `window.on('windowSizeChange')` and publishes HarmonyOS width classes (`xs < 320vp`, `sm 320–600vp`, `md 600–840vp`, `lg 840–1440vp`, `xl >= 1440vp`) so layouts adapt automatically.
- **Split-Ready Root Navigation:** Root `Navigation` + `NavPathStack` with `routerMap` uses `NavigationMode.Stack` on `sm` (phone MVP) and switches cleanly to `NavigationMode.Split` on `md`/`lg`/`xl` (Pad / 2-in-1 / PC) in Phase 3.
- **Device-Agnostic UI Rules:** No hardcoded phone pixel widths; constrained max reading column width on wide viewports; `focusable(true)` and standard scroll containers compatible with keyboard/mouse wheel/trackpad; `module.json5` `deviceTypes` starts with `["phone"]` and expands to `["phone", "tablet", "2in1"]` in Phase 3.
- **HAR → HSP Upgrade Path:** Keep HARs while `entry` is the sole HAP; promote `common_ui` to an HSP in Phase 3 when introducing `FormExtensionAbility` or additional HAPs.

---

## 3. Networking Layer

### Primary HTTP Stack: `@kit.RemoteCommunicationKit` (`rcp`)
- Verified present in installed `HarmonyOS 26.0.1` SDK (`@hms.collaboration.rcp`).
- Two **strictly separated** `rcp.Session` instances:
  1. **`BbsHttpClient`:** Carries PKU BBS session cookies (only for allowlisted `bbs.pku.edu.cn` HTTPS URLs), rate limiter, and `AuthExpiryInterceptor`.
  2. **`UnauthenticatedHttpClient`:** Zero cookies, used for external media/image hosts (if any) and reserved for future translation API providers—architecturally guaranteeing BBS cookies can **never** leak outside PKU BBS.
- Fallback option: `@kit.NetworkKit` (`http`) if any SDK edge case arises in Phase 0.

### `BbsHttpClient` Interceptor Pipeline
```text
Outgoing Request
  1. RequestDedup & Coalesce     (collapse identical concurrent GETs)
  2. RateLimitInterceptor        (token bucket + max concurrency semaphore)
  3. HostAllowlistInterceptor    (verify HTTPS + allowed PKU BBS domain policy)
  4. CookieInjectInterceptor     (attach PKU BBS cookies ONLY for allowlisted BBS hosts)
  5. HeadersInterceptor          (User-Agent, Accept, Accept-Language, Referer policy)
  6. RedactedLoggingInterceptor  (debug-only metadata; strips Cookie/Set-Cookie/Authorization)
        ▼
  [ RCP Network Transport ]
        ▼
Incoming Response
  7. CookieCaptureInterceptor    (capture Set-Cookie from allowlisted BBS hosts -> sync to store)
  8. AuthExpiryInterceptor       (detect 401 / login-redirect -> emit SessionExpired event)
  9. RetryBackoffInterceptor     (idempotent GET only: Retry-After + backoff on 429/503; 0 retries on POST)
 10. ErrorMappingInterceptor     (translate transport/HTTP errors into typed AppError)
```

---

## 4. Cookie & Session Management

### Verified HarmonyOS 26.0.1 SDK Signatures (`@ohos.web.webview.d.ts`)
- `webview.WebCookieManager.fetchCookieSync(url: string, incognito?: boolean, includePartitionedCookies?: boolean): string`
- `webview.WebCookieManager.configCookieSync(url: string, value: string, incognito: boolean, includeHttpOnly: boolean): void`
- `webview.WebCookieManager.saveCookieAsync(): Promise<void>`
- `webview.WebCookieManager.clearAllCookiesSync(incognito?: boolean): void`

### Core Constraint & Cookie Bridge
ArkWeb (`@kit.ArkWeb`) and RCP (`@kit.RemoteCommunicationKit`) maintain **separate cookie storage spaces**:

```text
┌─────────────────────────────┐         UI Thread Only         ┌──────────────────────────────┐
│  ArkWeb (PKU IAAA Login)    │ ─── fetchCookieSync(url) ────► │     SessionCookieManager     │
│  webview.WebCookieManager   │ ◄── configCookieSync(url,...) ─│ (in-memory host-scoped jar)  │
└─────────────────────────────┘         + saveCookieAsync()    └──────────────┬───────────────┘
                                                                              │ inject / capture
                                                                              ▼
                                                               ┌──────────────────────────────┐
                                                               │  RCP CookieInjectInterceptor │
                                                               │ (strictly bbs.pku.edu.cn)    │
                                                               └──────────────────────────────┘
```

### Design Rules
1. **UI-Thread Affinity:** All `WebCookieManager` calls run on the main/UI thread; `rcp` interceptors read from the in-memory `SessionCookieManager` snapshot and post reverse updates back to the UI thread.
2. **Full URL Requirement:** Pass full HTTPS origins (e.g., `https://bbs.pku.edu.cn`) to avoid error `17100002`.
3. **Immediate Disk Flush:** Call `saveCookieAsync()` immediately after login cookie capture and after logout wipe (don't rely solely on ArkWeb's ~30s periodic flush).
4. **Cold-Start Restoration (Verified in M0.1 — 2026-12-26):** `WebCookieManager.fetchCookieSync('https://bbs.pku.edu.cn')` captures `PHPSESSID` and `_Host-bbs_session`, authenticates `rcp` requests (`HTTP 200`, `49,945` bytes at `https://bbs.pku.edu.cn/home`), and persists cleanly across cold starts via `saveCookieAsync()`. No `@kit.AssetStoreKit` cookie mirroring is needed for cold start.
5. **Host Allowlist Enforcement:** `CookieInjectInterceptor` attaches BBS cookies strictly to `https://bbs.pku.edu.cn`; cross-origin redirects strip the `Cookie` header.
6. **Complete Logout Procedure:**
   1. `WebCookieManager.clearAllCookiesSync()` + `saveCookieAsync()`
   2. Clear in-memory `SessionCookieManager` jar
   3. Delete any `@kit.AssetStoreKit` session record (if used)
   4. Purge user-private RDB caches
   5. Emit `AuthState.Unauthenticated` → return to Sign In screen.

---

## 5. WebView Login Bridge (PKU IAAA Unified Identity Verification)

### Flow & Security Hardening
Because PKU BBS requires login via **PKU IAAA unified identity verification** to read content, `LoginWebViewPage` is a core MVP component:
- **Zero Native Password Inputs:** App never renders username/password inputs and never injects JS to inspect form inputs, DOM password fields, or keystrokes.
- **Strict Multi-Hop Domain Allowlist (`onLoadIntercept` — Tightened after M0.1):**
  - Permits navigation strictly to `about:blank` or `https://` on the exact verified hosts: **`bbs.pku.edu.cn`** and **`iaaa.pku.edu.cn`** (broader `*.pku.edu.cn` wildcard removed).
  - Blocks arbitrary third-party redirects inside the login WebView (or opens non-auth help links externally without cookies).
- **Hardened WebView Settings:** `fileAccess(false)`, `geolocationAccess(false)`, `mixedMode(MixedMode.None)`, standard JS enabled for IAAA login/MFA/CAPTCHA interactivity.
- **Completion Detection (`[Needs Verification in Phase 0 M0.1]`):**
  - Observe `onPageEnd` / URL navigation back from PKU IAAA to `bbs.pku.edu.cn`.
  - Sync cookies on UI thread via `WebCookieManager.fetchCookieSync('https://bbs.pku.edu.cn')` → verify authenticated state via a lightweight read-only `BbsHttpClient` call → call `saveCookieAsync()` → close login view and emit `AuthState.Authenticated`.
- **Escape Hatches:** Visible **Reload**, **Cancel**, and **Clear WebView Cookies & Retry** controls if an IAAA login session gets stuck.

---

## 6. i18n Structure & Reserved Translation Port

### 6.1 MVP i18n Architecture (`zh_CN` Active; `en`/`ko`/`ja` Ready)
- **Zero Hardcoded UI Copy:** All user-facing strings, accessibility descriptions, date/count patterns, and error messages live in HarmonyOS string resources (`base/element/string.json` & `zh_CN/element/string.json`) referenced via `$r('app.string.*')`.
- **Runtime Language Hook:** Wrap `@kit.LocalizationKit` (`i18n`) behind a lightweight `LocaleManager` in `common_core` so adding `en_US`, `ko_KR`, and `ja_JP` string tables in Phase 3 requires only adding resource files and toggling the Settings selector.

### 6.2 Reserved Content Translation Port (Deferred Implementation)
- **Verified SDK Audit Finding:** Inspection of `C:\Program Files\Huawei\DevEco Studio\sdk\default` (`HarmonyOS 26.0.1` API 26) confirmed **no built-in general text-translation Kit exists** (`@kit.NaturalLanguageKit` only supports entity recognition and word segmentation).
- **MVP Boundary:** MVP ships **no translation provider and no external translation calls**. Only a lightweight interface contract (`TranslationProvider`, `TranslationRequest`, `TranslationResult`) is reserved in `common_core`, paired with a `NoOpTranslationProvider` default.
- **Phase 3 Plug-In Path:** When multilingual UI (`en`/`ko`/`ja`) is implemented, `commons/common_translation` plugs in behind `TranslationProvider` using `UnauthenticatedHttpClient` (zero BBS cookies), local RDB caching `(sha256(text), targetLang, providerId)`, and `@kit.AssetStoreKit` for any user-supplied API keys.

---

## 7. Local Storage & Cache Strategy

| Tier | HarmonyOS Kit / API | Stored Data | Retention / Eviction | Backup Policy |
| :--- | :--- | :--- | :--- | :--- |
| **L1 Memory Cache** | In-memory LRU map (`common_storage`) | Parsed Top Ten, board directory, recent thread pages | Short TTL (1–5 min) + bounded item count | N/A |
| **L2 Structured DB** | `@kit.ArkData` (`relationalStore` / SQLite) | Local Favorite Boards, Bookmarked Threads, Reading History (thread ID + last floor), cached thread summaries; Phase 2 drafts; Phase 3 offline threads & translation cache | Favorites persist until removed; cached snapshots pruned by LRU quota | Non-sensitive favorites/settings eligible; exclude auth & private caches |
| **L3 Preferences** | `@kit.ArkData` (`preferences`) | Theme mode, font scale, image auto-load policy, disclaimer accepted version, cache cap (plus future locale/translation settings) | Persistent app settings | Safe for non-sensitive preferences |
| **L4 File Cache** | `@kit.CoreFileKit` (`context.cacheDir`) | Downloaded thread images, thumbnails, attachments | Bounded LRU quota (default `150 MB`), manual clear in Settings | Excluded (`cacheDir`) |
| **Secure Secret Store** | `@kit.AssetStoreKit` (`asset`) | Optional mirrored session cookie blob (if needed for cold start) + future user-supplied translation API keys | Session wiped on Logout | **Strictly excluded from backup** |

---

## 8. BBS Data Source Strategy (API vs. HTML/JSON Parsing)

### Adapter-Driven Design
```text
Feature ViewModel ──► BbsRepository (common_core) ──► BbsDataSource (data/bbs_datasource)
                                                         ├──► JsonBbsDataSource (if Phase 0 confirms JSON/XHR)
                                                         └──► HtmlBbsDataSource (if Phase 0 requires HTML parsing / hybrid)
```

### Decision Hierarchy (Resolved in Phase 0 M0.2)
1. **Priority 1 — Structured JSON / XHR Endpoints (`[Needs Verification]`):** If `bbs.pku.edu.cn` exposes clean JSON responses used by its web client (and using them respects site rules), decode into strictly typed ArkTS DTOs → Domain models.
2. **Priority 2 — Deterministic Pure-ArkTS HTML Parsing (`[Needs Verification]`):** Fetch HTML via `BbsHttpClient` (`rcp`) and parse off the UI thread via `@kit.ArkTS` `TaskPool`. Avoid Node-dependent libraries (`cheerio`, `jsdom`) incompatible with ArkTS strict AOT mode; use `@ohos.convertxml` only for strict XHTML or a small dependency-free ArkTS parser covered by fixture unit tests.
3. **Fallback:** Avoid hidden live WebViews for routine scraping (high memory/battery cost). On `ParseError`, show an inline **Open Original Web Page** action.

---

## 9. Error Handling & Rate Limiting

### Typed Error Taxonomy (`AppError` in `common_core`)
- `NetworkOfflineError`, `NetworkTimeoutError`, `TlsError`
- `AuthRequiredError` / `SessionExpiredError` (triggers WebView re-auth prompt without discarding reading context)
- `NotFoundError` (deleted thread / missing board `[Needs Verification]`)
- `RateLimitedError` (carries optional `retryAfterMs`)
- `UpstreamServerError` (`5xx`)
- `ParseError` (upstream HTML/JSON schema drift → triggers browser fallback option)
- `StorageError`

### Rate Limiting & Politeness Controls
- **Concurrency Semaphore:** Max `2–3` simultaneous BBS metadata/HTML/JSON requests; max `4` simultaneous image fetches.
- **Token Bucket Throttle:** Conservative sustained request rate (e.g., burst `4`, steady `1–2 req/s`, tunable after Phase 0).
- **In-Flight Deduplication:** Identical concurrent `GET` requests coalesce to one pending Promise.
- **UI Refresh Cooldown:** Pull-to-refresh enforces a minimum cooldown (e.g., `5–10s`) unless cache is empty.
- **Retry Policy:** Max `2` retries with `Retry-After` / exponential backoff on idempotent `GET` (`429`/`502`/`503`/`504`); **0 automatic retries** on Phase 2 write requests (`POST`/`PUT`/`DELETE`).

---

## 10. Privacy & Security Boundaries

| Boundary | Enforcement Mechanism |
| :--- | :--- |
| **No Plaintext Passwords** | Architectural & code-review ban on native password inputs, JS password scraping, or credential persistence (including PKU IAAA). |
| **No Host Browser Cookie Access** | Never reads Edge/Chrome/OS browser cookie databases; sessions come solely from explicit in-app WebView login. |
| **Cookie Domain Isolation** | `BbsHttpClient` attaches cookies only to allowlisted `https://bbs.pku.edu.cn`; `UnauthenticatedHttpClient` (external images, future translation providers) has zero cookie access. |
| **Secure Secret Storage** | Any optional mirrored session blob (and future user API keys) stored in `@kit.AssetStoreKit` (`DEVICE_UNLOCKED`), excluded from backups. |
| **Log Redaction** | `SafeLogger` strips `Cookie`, `Set-Cookie`, `Authorization`, and token patterns at all log levels; body logging disabled in release builds. |
| **Untrusted Content (XSS)** | BBS posts parse into typed text/quote/link/image spans rendered natively via ArkUI—never injected as raw HTML into an elevated WebView. |
| **TLS Integrity & Minimal Permissions** | System CA validation enforced; MVP requests only `ohos.permission.INTERNET` and `ohos.permission.GET_NETWORK_INFO`. |
| **Zero Telemetry** | No analytics, crash-reporting trackers, or ad SDKs bundled. |

---

## 11. Testing Strategy

### 11.1 Offline Unit Tests (ArkTS / Hypium)
- **Parser Contract Tests:** Feed redacted Phase 0 HTML/JSON fixtures into `BbsDataSource` parsers (normal threads, nested quotes, deleted posts, attachments, malformed HTML → `ParseError`).
- **Networking & Security Tests:** Unit test `RateLimitInterceptor`, concurrency semaphore, deduplication, `0`-retry on `POST`, `CookieInjectInterceptor` host allowlist & redirect stripping, `UnauthenticatedHttpClient` zero-cookie invariant, and `SafeLogger` redaction.
- **ViewModel & Breakpoint Tests:** Pagination, "OP Only" filtering, session-expiry recovery, offline cache fallback, and `BreakpointManager` width-class transitions.

### 11.2 Integration Tests (Mocked Transport)
- End-to-end Repository + RDB Cache + Mocked `rcp` transport covering stale-while-revalidate, offline fallback, and local favorites persistence.

### 11.3 Emulator & Device Verification (DevEco Studio Emulator First, Physical Phone Later)
- Manual & instrumented checklist:
  - First-launch Unofficial Disclaimer → PKU IAAA WebView Login → Cookie sync → app restart persistence → Sign Out complete wipe.
  - Core read flows (Top Ten, Boards, Thread List, Thread Detail/Replies, Search, Local Favorites).
  - Light/Dark/System themes, Font Size S–XL, Screen Reader labels, `48vp` touch targets, and Airplane Mode offline transition.

### 11.4 Ethical Live-Testing Rule
- Automated tests and CI pipelines must **never** issue requests to live `bbs.pku.edu.cn` or PKU IAAA. Live verification is strictly manual, human-initiated, and low-frequency during Phase 0 spikes and smoke checks.
