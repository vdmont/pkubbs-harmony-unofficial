# Development Log (DEVLOG) — PKUBBS for HarmonyOS NEXT

> **Purpose:** Chronological engineering record of discovery spikes, architectural decisions, implementation milestones, blockers, and next steps.  
> **Operating Rules:**
> 1. Update this log after **every meaningful step** (spike, architecture decision, milestone completion, or significant bugfix).
> 2. Add new entries at the **top** (reverse-chronological order) using the standard template below.
> 3. **Security Rule:** Never paste real cookies, session tokens, user IDs, passwords, or private BBS content into this log.

---

## Reusable Entry Template

```markdown
## YYYY-MM-DD — <Short Milestone or Spike Title>

### Date
YYYY-MM-DD

### Goal
- Clear, concise objective for this session/milestone.

### Completed
- Concrete outputs delivered (links to docs, spikes, modules, or tests).

### Technical decisions
- Key decisions made, rationale, and alternatives rejected.

### Problems / blockers
- Issues encountered, unverified assumptions, or external dependencies blocking progress.

### Next steps
- Immediate, small, actionable next steps in priority order.

### Files changed
- `path/to/file` — short summary of change.

### Open questions
- Unresolved questions requiring user input or a follow-up spike.
```

---

## 2026-12-28 — v1.0.0 Release Preparation (README, Installation Guide, Tag & GitHub Release)

### Date
2026-12-28

### Goal
- Wrap up Phase 3 (`v1.0.0`) after live physical-device confirmation of M3.6 rich-text, offline KaTeX, code blocks, and edit/delete flows.

### Completed
- Rewrote `README.md` with full `v1.0.0` feature summary, unofficial notice, privacy guarantees, and MIT + KaTeX third-party attribution.
- Created `docs/INSTALL.md` with step-by-step DevEco Studio Automatic Signing, CLI `hvigorw` + `hdc install -r`, Emulator, persistent IAAA login, and troubleshooting instructions.
- Updated `ROADMAP.md` marking M3.6 and Phase 3 exit criteria complete for `v1.0.0`.
- Verified all 3 unit test suites and `verify_mvp_release.js` (`0` secrets, `391` keys across `5` locales), committed, tagged `v1.0.0`, pushed to GitHub, and published GitHub Release `v1.0.0`.

### Files changed
- `README.md`
- `docs/INSTALL.md`
- `ROADMAP.md`
- `DEVLOG.md`

---

## 2026-12-28 — Phase 3 M3.6: Rich HTML + Offline KaTeX (L1), Option A Tools Menu, Edit/Delete & UX Polish

### Date
2026-12-28

### Goal
- Deliver all 7 post-install UX and feature upgrades: edit/delete own posts, rich BBS HTML + offline KaTeX (`L1`) rendering, remove persistent unofficial banner from reading screens, native notification routing, quote stripping in tree mode, continuous thread scrolling default + pull-to-refresh, and Option A top-right `···` frosted-glass reading tools menu.

### Completed
- **Offline KaTeX (`L1`, MIT, 546 KB):** Bundled `katex@0.16.21` (`katex.min.js`, `.woff2`-only `katex.min.css`, 20 fonts, `LICENSE`) and strict offline `math.html` under `entry/src/main/resources/rawfile/katex/`. Built sandboxed `KaTeXFormulaView.ets` (`resource://` only, zero external network) and shared `RichBlocksView.ets`.
- **Rich HTML Parser (`BbsHtmlToBlocks.ets`):** Parses TipTap rich HTML (`strong`/`em`/`u`/`s`/`code`/`span` ANSI fg/bg/`blockquote`/`pre`/`a`/`<code data-math="math|tex">`) and extracts server-rendered KaTeX `<annotation encoding="application/x-tex">` cleanly; converts back to Markdown for Edit Post mode.
- **Edit & Delete Own Posts:** Verified `POST /api/posts/<id>/delete` (`DvSSvBPe.js`) and `POST /api/posts/<id>/revisions` (`CfgcJJPS.js`); added `EditPostSeed` / `EditPostRequest`, `getPostForEdit()`, `editPost()`, `deletePost()` (`0` auto-retries), author-only Edit/Delete bar on `FloorActionWheelOverlay`, opaque delete confirm modal, and `mode: 'edit'` in `ComposePage`.
- **Notifications Native Routing:** Verified `POST /api/notifications/<id>/open` (`Bmo1KosI.js`); removed top-bar link icon and wired native routing into `ThreadDetailPage` / `BoardThreadsPage` with unavailable-post notice instead of WebView fallback.
- **Quote Cleanup (Tree Mode):** Broadened inline quote marker regex (catches OP self-replies / `LJ日记` variants), stripped quote wrappers from `bodyHtml`, and hid redundant quotes in Tree mode for nested and root-OP replies.
- **Continuous Thread Scroll & Option A Tools Menu:** Added `APP_STORAGE_THREAD_FEED` (default `CONTINUOUS`) + Settings toggle; wrapped `ThreadDetailPage` `List` in native `Refresh` with `onReachEnd` auto-pagination; replaced top-bar refresh button with Option A `···` frosted-glass popover (`离线保存`, `跳转楼层`, `等宽字体`, `翻译本帖`).
- **Cleaner Reading Chrome:** Removed persistent `UnofficialBanner` from reading/browsing screens (kept on Disclaimer, Login, Splash, and Settings → About).
- **Theme Reactivity:** Added `APP_STORAGE_IS_DARK_MODE` synced from `EntryAbility` & `SettingsView` so KaTeX and RichBlocks adapt live to Light/Dark Mode.
- **Hotfix (KaTeX `runJavaScript` Crash):** Diagnosed via `hidumper -s 1201 -a '-p Faultlogger'` (`TypeError: Cannot read property code of undefined` at `KaTeXFormulaView.ets:50:62`). ArkWeb invokes `runJavaScript` callback with `err === undefined` on success; fixed check to `err !== null && err !== undefined` and added `isDisappeared` lifecycle guard.
- **Hotfix (Display KaTeX, `hljs` Code Blocks & Edit Seed Endpoint):**
  - Switched `getPostForEdit()` from display endpoint `/api/posts/<id>` to official raw-source endpoint `GET /api/content/posts/<id>` (verified from `Vyo4499E.js`), fixing polluted Unicode math and `hljs` spans in Edit mode.
  - Stripped inner highlight.js `<span>` tags inside `<pre><code>` blocks in `BbsHtmlToBlocks.ets`.
  - Preserved server pre-rendered KaTeX HTML (`.bbs-math` / `.katex-display` / `.katex` without `<annotation>`) and rendered it via an XSS-whitelisted DOM cloner (`cloneSafeKatexHtml`) in `rawfile/katex/math.html` (with SVG `currentColor` for dark mode radicals).

### Files changed
- `entry/src/main/resources/rawfile/katex/*`
- `commons/common_core/src/main/ets/{layout/Breakpoint.ets,model/BbsModels.ets}`, `commons/common_core/Index.ets`
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets`
- `data/bbs_datasource/src/main/ets/parser/{BbsHtmlToBlocks.ets,ThreadDetailParser.ets,NotificationsParser.ets}`, `data/bbs_datasource/src/main/ets/repository/PkuBbsRepository.ets`, `data/bbs_datasource/Index.ets`
- `entry/src/main/ets/views/{KaTeXFormulaView.ets,RichBlocksView.ets,FloorActionWheelOverlay.ets,ThreadDetailPage.ets,ComposePage.ets,NotificationsPage.ets,SettingsView.ets,BoardThreadsPage.ets,SearchPage.ets,ThreadPreviewPage.ets,WebFallbackPage.ets}`
- `entry/src/main/ets/{entryability/EntryAbility.ets,model/NavRouteParams.ets,pages/Index.ets}`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json`
- `docs/spikes/03-write-and-notifications-spike.md`, `DEVLOG.md`

---

## 2026-12-28 — Session Persistence Fix (Option 1: Set-Cookie Writeback & Remember-Me IAAA Shortcut)

### Date
2026-12-28

### Goal
- Address the ~3–6 hour login expiry reported on physical device without introducing any client-side password handling or weakening cookie-domain isolation.

### Completed
- **Investigation findings (verified read-only):**
  - Confirmed zero client-side session timers in app code; session invalidation only triggers on `/login` redirect or HTTP `401`.
  - Confirmed PKU BBS's login page (`/login`, Nuxt chunks `CKwVUxbx.js`, `jYFMC0im.js`, `BHjj78ek.js`) defaults `remember` (`下次自动登录`) to `false`, causing `/auth/iaaa` to send `__Host-bbs_login_remember` with `Max-Age=0`; `/auth/iaaa?remember=1` sends `Max-Age=1200` for persistent login.
  - Identified that `BbsHttpClient`'s RCP interceptor was not writing server `Set-Cookie` headers back into ArkWeb / `SessionCookieManager`.
- **Client-side `Set-Cookie` writeback (`common_network`):**
  - Added `PKU_BBS_IAAA_REMEMBER_URL` (`https://bbs.pku.edu.cn/auth/iaaa?remember=1`) and `HostAllowlist.isCookieDomainAllowedForBbs()` (allows host-only or exact `bbs.pku.edu.cn` / `.bbs.pku.edu.cn` only).
  - Added `SessionCookieManager.applySetCookieHeaders()` using 4-arg `WebCookieManager.configCookieSync(origin, line, false, true)` (API 14+ for `HttpOnly` cookies), immediate `syncFromWebView()`, and a coalesced 1.5s `saveCookieAsync()` disk flush (cancelled cleanly on `clearAllCookies()`). Never logs cookie values.
  - Added `serializeResponseCookieForBbs()` (enforcing RFC 6265bis `__Host-` / `__Secure-` rules) and `extractSetCookieLinesForBbs()` in `BbsHttpClient.ets`, wired into `BbsCookieAndRedactionInterceptor.intercept()`. Updated `extractResponseCookieNames()` to read all `Set-Cookie` array entries.
- **Persistent IAAA login shortcut (`entry`):**
  - Added a capsule button (`login_iaaa_remember_btn`) in `LoginWebViewView.ets` loading `PKU_BBS_IAAA_REMEMBER_URL` directly inside the allowlisted WebView, and updated `login_hint` across all 5 locales (`base`, `zh_CN`, `en_US`, `ko_KR`, `ja_JP` → `379` matched keys each).

### Files changed
- `commons/common_network/src/main/ets/security/HostAllowlist.ets`
- `commons/common_network/Index.ets`
- `commons/common_network/src/main/ets/cookie/SessionCookieManager.ets`
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets`
- `entry/src/main/ets/views/LoginWebViewView.ets`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json`
- `DEVLOG.md`

---

## 2026-12-28 — Phase 3 M3.5: Rich Markdown-to-BBS-HTML Composer & Media Attachments

### Date
2026-12-28

### Goal
- Implement Phase 3 M3.5: formatting toolbar, Markdown→PKU-BBS-HTML serializer with exact TipTap-compatible tags (bold, italic, underline, strike, 16-color fg/bg, quotes, code blocks, inline math & display TeX, safe links/images), live native preview, and multipart image attachment upload/cleanup.

### Completed
- **GET-Only Editor Contract Verification (`docs/spikes/03-write-and-notifications-spike.md`):**
  - Verified exact TipTap HTML serialization (`<code data-math="math|tex">`, `<span style="color|background-color: #RRGGBB">`, `/media/...` image regex), 16-color ANSI palette, `POST /api/attachments` FormData (`target`, `uploadKey`, `file`, `20 MB` / `4096 px` / `20` attachments), and `DELETE /api/attachments/uploads/<id>` from public Nuxt bundles (`CfgcJJPS.js`, `B_1BWyBz.js`, `DBbhaki0.js`, `BJSEZng8.js`, `ixsnlR9I.js`).
- **Core Models & Markdown→BBS-HTML Serializer (`common_core`, `bbs_datasource`):**
  - Added `UploadedMediaAttachment` and optional `mediaIds?: number[]` on `CreateTopicRequest` / `CreateReplyRequest`.
  - Created `MarkdownToBbsHtml.ets` producing both a native ArkUI preview AST (`PreviewBlock`, `InlineStyleSpan`) and XSS-escaped PKU-BBS-compatible HTML. Rejects non-hex colors, `javascript:` links, unsafe code languages, and external `![alt](url)` image paths (fixed `!<a href=...>` fallback caught by transpiled unit test).
- **Multipart Upload & Temp Cleanup (`common_network`, `bbs_datasource`):**
  - Added `postMultipart()` and `deleteRequest()` on `BbsHttpClient` (`0` automatic retries, `origin` + `referer` + `x-csrf-token`, host-allowlisted, zero payload/cookie/CSRF logging).
  - Updated `createTopic()` / `createReply()` to serialize via `MarkdownToBbsHtml.toHtml()` (checking `HTML_MAX_BYTES = 1048576`) and include `mediaIds`.
  - Added `uploadAttachment()` and `deleteTemporaryAttachment()` to `PkuBbsRepository`.
- **Upgraded `ComposePage.ets`:**
  - Added **Edit / Preview** segmented toggle with native `Span`-based rich preview (reused inside the opaque **Confirm & Publish** modal).
  - Added horizontal formatting toolbar (**B**, **I**, **U**, **S**, **Color**, **BG**, **Quote**, **Code**, **Σ**, **TeX**, **Link**, **Image**) with expandable 2-row 16-color ANSI swatch grid.
  - Added `PhotoViewPicker` + magic-byte MIME detection + `ImageSource`/`ImagePacker` resize/compress (`<= 4096 px`, `<= 20 MB`) pipeline (all binary/native handles strictly local, never `@State`), uploaded attachments list with **Insert** / **Remove**, and multi-device polish (`maxReadWidthVp`, `BarState.Auto`, `HoverEffect.Highlight`, `Esc`).
- **Localization, Tests & Verification:**
  - Synced 25 new M3.5 string keys identically across all 5 locales (`378` matched keys each).
  - `test_markdown_to_bbs_html.js` (transpiling real `.ets` via DevEco TypeScript compiler): `PASS` (9/9 test groups).
  - `verify_mvp_release.js`: `PASS` (`139` files, `0` secrets, `76` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `0` `@State` binary/native proxies, `378` keys across `5` locales).
  - `hvigorw.bat assembleHap`: `BUILD SUCCESSFUL in 21 s 599 ms`.

### Technical decisions
- **Strict GET-only contract verification:** Zero autonomous POST/DELETE requests sent to `bbs.pku.edu.cn`.
- **Native ArkUI `Span` preview over embedded WebView:** Fast, zero-memory-overhead, Light/Dark adaptive preview matching the rest of the native client.
- **No broad storage permissions:** Uses `PhotoViewPicker` for zero-permission image selection.

### Problems / blockers
- Physical phone connection status checked in final step; if disconnected, signed HAP is built and ready at `entry/build/default/outputs/default/entry-default-signed.hap`.

### Next steps
- User tests the rich toolbar, 16-color swatches, live preview, image picker/upload, and publishing manually on a designated test board.
- Optional: commit & push M3.4 + M3.5 to `https://github.com/vdmont/pkubbs-harmony-unofficial.git` when ready.
- Next milestone per `ROADMAP.md`: **M3.6 Release & Official Consultation Readiness**.

### Files changed
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `Index.ets`
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets`
- `data/bbs_datasource/src/main/ets/parser/MarkdownToBbsHtml.ets`, `repository/PkuBbsRepository.ets`, `Index.ets`
- `entry/src/main/ets/views/ComposePage.ets`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` (`378` matched keys)
- `docs/spikes/03-write-and-notifications-spike.md`, `ROADMAP.md`, `DEVLOG.md`

### Open questions
- None.

---

## 2026-12-27 — Phase 3 M3.4: HarmonyOS Service Cards (`@kit.FormKit`) & GitHub SHA-256 Push

### Date
2026-12-27

### Goal
- Push Phase 2 & Phase 3 M3.1–M3.3 to `https://github.com/vdmont/pkubbs-harmony-unofficial.git`.
- Implement Phase 3 M3.4: HarmonyOS desktop Service Cards (`2*4` & `4*4`) backed by a shared local Top Ten snapshot with deep-link routing into `EntryAbility`.
- Investigate `2in1` / `MatePad Edge` availability in DevEco Studio `26.0.1.450`.

### Completed
- **GitHub Repository Push (`origin main` + `v1.0.0-mvp`):**
  - Secret-check passed (`verify_mvp_release.js`: `0` secrets).
  - Diagnosed push error (`the receiving end does not support this repository's hash algorithm`): local `.git` was `sha1` while the empty GitHub remote advertised `object-format=sha256`.
  - Migrated local `.git` cleanly to `sha256` using binary-safe Node `git fast-export --all | git fast-import` (backup preserved in conversation scratch), renamed branch to `main`, verified zero working-tree diffs, and pushed `main` + tag `v1.0.0-mvp` to GitHub.
- **M3.4 HarmonyOS Service Cards (`@kit.FormKit`):**
  - Created `TopTenWidgetSnapshotStore.ets` sharing non-sensitive Top Ten JSON snapshots (`widget_topten_snapshot.json`) and registered form IDs (`widget_form_ids.json`) across `EntryAbility` and `EntryFormAbility` via `fileIo` (UTF-8 encode/decode, guaranteed fd closing, flat scalar binding payload, stale form pruning on code `16501001`).
  - Created `EntryFormAbility.ets` (`FormExtensionAbility`) handling `onAddForm`, `onUpdateForm`, `onFormEvent`, `onRemoveForm`, and `onAcquireFormState` with zero network requests inside the extension.
  - Created FormRenderer-safe `TopTenCard.ets` (`2*4` shows top 3, `4*4` shows top 6, adaptive Light/Dark colors via `$r('app.color.*')`, unofficial tag, empty "Open to refresh" state, `postCardAction` `router` deep-linking).
  - Added `entry/src/main/resources/base/profile/form_config.json` and registered `EntryFormAbility` under `extensionAbilities` in `entry/src/main/module.json5`.
  - Updated `EntryAbility.captureDeepLink()` to parse and allowlist-validate `widgetDetailPath` from widget `router` params via `DeepLinkParser`.
  - Wired `TopTenView` to refresh the snapshot on cached/live loads, and wired `SettingsView.signOut()` + `SpikeDiagnosticsView.logoutAndClear()` to clear the widget snapshot immediately on logout.
- **Localization, Tests & Verification:**
  - Synced 6 new widget string keys across all 5 locales (`353` matched keys each).
  - `test_widget_snapshot.js`: `PASS` (empty, `2*4`, `4*4`).
  - `verify_mvp_release.js`: `PASS` (`138` files, `0` secrets, `75` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `0` `@State` binary/native proxies, `353` keys across `5` locales).
  - `hvigorw.bat assembleHap`: `BUILD SUCCESSFUL in 12 s 353 ms`.
  - Installed `entry-default-signed.hap` on `5MT0226127005615` (`install bundle successfully.`).
- **`2in1` / `MatePad Edge` Investigation:**
  - Verified via `Emulator.exe -screenProfileList -details` that `2in1` profiles list `MateBook Pro` and `2in1_Foldable` lists `MateBook Fold` / `MateBook Fold S`. `MatePad Edge` is not yet included as a built-in screen profile in DevEco Studio `26.0.1.450`. Foldables (`Mate X8` etc.) are separate from `2in1` (`phone_all_x86`).

### Technical decisions
- Kept `EntryFormAbility` inside `entry` so it shares `appContext.filesDir` directly with `EntryAbility` and avoids unnecessary HSP migration before AppGallery release.
- Flattened `FormBindingData` keys (`t0Title`..`t5Path`) for reliable `@LocalStorageProp` binding in FormRenderer.

### Problems / blockers
- None.

### Next steps
- User pins the **未名十大** (`2*4` or `4*4`) Service Card on the phone Home screen to verify Light/Dark rendering, refresh sync, thread deep-link launch, and logout wipe.
- Next milestone per `ROADMAP.md`: **M3.5 Rich Markdown-to-BBS-HTML Composer & Media Attachments**.

### Files changed
- `entry/src/main/ets/services/TopTenWidgetSnapshotStore.ets`
- `entry/src/main/ets/entryformability/EntryFormAbility.ets`
- `entry/src/main/ets/widget/pages/TopTenCard.ets`
- `entry/src/main/resources/base/profile/form_config.json`
- `entry/src/main/module.json5`
- `entry/src/main/ets/entryability/EntryAbility.ets`
- `entry/src/main/ets/views/TopTenView.ets`, `SettingsView.ets`, `SpikeDiagnosticsView.ets`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` (`353` matched keys)
- `ROADMAP.md`, `DEVLOG.md`

### Open questions
- None.

---

## 2026-12-27 — Phase 3 M3.3: HarmonyOS Pad, 2-in-1 & PC Adaptation

### Date
2026-12-27

### Goal
- Enable native multi-device support for HarmonyOS **Pad (`tablet`)**, **Foldable**, and **2-in-1 / PC (`2in1`)** with split-pane Master-Detail layout, persistent state across window resizing, vertical Side Navigation Rail, desktop hover/scrollbar ergonomics, and keyboard shortcuts.

### Completed
- **Multi-Device Manifest & Responsive Breakpoints (`module.json5`, `Breakpoint.ets`, `EntryAbility.ets`):**
  - Expanded `deviceTypes` to `["phone", "tablet", "2in1"]`; added `supportWindowMode: ["fullscreen", "split", "floating"]`, `minWindowWidth: 360`, and `minWindowHeight: 500`.
  - Added `APP_STORAGE_NAV_DEPTH`, `BreakpointHelper.navBarWidthVp(bp)`, and `BreakpointHelper.maxReadWidthVp(bp)`.
  - Updated `EntryAbility.updateBreakpointFromPx()` to prefer `window.getUIContext().px2vp()` with display-density fallback for accurate multi-window resizing; added `onConfigurationUpdate()` to bump `pkubbs_config_version`.
- **Split-Pane Master-Detail Shell & Side Rail (`Index.ets`):**
  - Configured `NavigationMode.Split` on `md`/`lg`/`xl` breakpoints with `navBarWidth`, `navBarWidthRange([300, 520])`, `minContentWidth(360)`, `enableDragBar(true)`, `enableModeChangeAnimation(true)`, and custom `splitPlaceholder`.
  - Kept a single `Tabs` instance in a fixed tree slot so resizing across `600vp` (`sm` ↔ `md`) preserves all tab and child state while toggling between the `68vp` left `SideNavigationRail` (tabs + Search + Notifications badge) and the phone `FloatingBottomDock`.
  - Primary left-pane clicks replace sibling `ThreadDetail` routes cleanly instead of stacking infinite detail pages.
- **Dark-Mode `SplitPlaceholder` Bug Caught & Fixed (`Index.ets`, `EntryAbility.ets`):**
  - Initial screenshot QA on unfolded `Mate X8` revealed `buildSplitPlaceholder()` rendered light in Dark Mode because `ComponentContent` was created in `aboutToAppear()` before async `setColorMode()` finished.
  - Deferred placeholder creation until `bootstrapReady === true`, watched theme/language/config keys to rebuild cleanly, and switched outer container background to `Color.Transparent` over `Navigation.backgroundColor($r('sys.color.background_secondary'))` with adaptive `app.color.*` tokens. Re-verified visually on `Mate X8` — seamless OLED Dark Mode match.
- **Desktop Ergonomics Across All Views:**
  - Added `HoverEffect.Highlight`, desktop `BarState.Auto` scrollbars, `EdgeEffect.Spring`, dynamic `maxReadWidthVp`, and keyboard shortcuts (`Ctrl+1–4`, `Ctrl+F`, `Ctrl+R / F5`, `Ctrl+← / →`, `Esc`) across `ThreadDetailPage`, `BoardThreadsPage`, `TopTenView`, `BoardsView`, `FavoritesView`, `SettingsView` (with Shortcuts reference card), `SearchPage`, and `NotificationsPage`.
  - Fixed `notifications_title` → `notif_title` resource key in `Index.ets`.
- **Localization, Tests & Verification:**
  - Synced 9 new M3.3 string keys identically across all 5 locales (`347` matched keys each).
  - `test_breakpoint_helper.js`: `PASS`.
  - `verify_mvp_release.js`: `PASS` (`134` files, `0` secrets, `72` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `0` `@State` binary/native proxies, `347` keys matched across `5` locales).
  - `hvigorw.bat assembleHap`: `BUILD SUCCESSFUL in 9 s 93 ms`.
  - Installed `entry-default-signed.hap` cleanly on `5MT0226127005615` (confirming `"tablet"`/`"2in1"` in `deviceTypes` passes signing and phone install).
  - Verified live unfolded split-pane layout, Side Rail, draggable divider, and Dark-Mode `SplitPlaceholder` on `Mate X8` (`2340×2424`, `MD`) with zero crashes.

### Technical decisions
- Keep `common_ui` as HAR until M3.4 adds `FormExtensionAbility` (cross-extension sharing).
- Keep `enableDragBar(true)` even with the expected static warning on `2in1` (no-op on desktop, helpful drag affordance on tablets/foldables).
- Keep `splitPlaceholderContent` as a plain `private` field (never `@State`).

### Problems / blockers
- `tablet_x86` (`MatePad Pro 13`) and `pc_all_x86` (`MateBook Pro`) emulator system images are not downloaded on this PC; only `phone_all_x86` (`phone`/`foldable`/`triplefold`/`widefold`) is installed locally.
- Minor visual polish noted for later: at `340vp` (`MD`) master width, the `十大热门` heading wraps to 2 lines next to the Search/Notification/Refresh pills (duplicate of the left rail buttons).

### Next steps
- Optional: run a secret-checked commit & push to `https://github.com/vdmont/pkubbs-harmony-unofficial.git` when the user requests it.
- Next milestone per `ROADMAP.md`: **M3.4 HarmonyOS Service Cards (`@kit.FormKit`)** or **M3.5 Rich Markdown-to-BBS-HTML Composer & Media Attachments**.

### Files changed
- `entry/src/main/module.json5`
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `Index.ets`
- `entry/src/main/ets/entryability/EntryAbility.ets`, `ets/pages/Index.ets`
- `entry/src/main/ets/views/ThreadDetailPage.ets`, `BoardThreadsPage.ets`, `TopTenView.ets`, `BoardsView.ets`, `FavoritesView.ets`, `SettingsView.ets`, `SearchPage.ets`, `NotificationsPage.ets`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` (`347` matched keys)
- `ROADMAP.md`, `DEVLOG.md`

### Open questions
- None.

---

## 2026-12-27 — Bugfix: Lightbox Image-Tap Crash (`@State ArrayBuffer` Proxy) & SaveButton/Share Hardening

### Date
2026-12-27

### Goal
- Fix the immediate app crash when tapping an inline image to open the full-screen Lightbox in `ThreadDetailPage`, and harden the Lightbox `SaveButton` and `Share` layout/IO.

### Completed
- **Root Cause Identified & Fixed (`ThreadDetailPage.ets`, `AuthenticatedImageView.ets`):**
  - Replaced `@State lightboxBytes: ArrayBuffer | null = null` and `@State lightboxUrl: string = ''` with `@State lightboxHasBytes: boolean = false` + plain `private` fields (`lightboxBytes`, `lightboxUrl`). In ArkUI V1 state management, `@State` wraps assigned `ArrayBuffer` instances in an `ObservedObject` `Proxy`, causing `byteLength` access during rerender to throw `TypeError: Method get ArrayBuffer.prototype.byteLength called on incompatible receiver`.
  - Stored `private rawPixelMap: image.PixelMap | null = null` in `AuthenticatedImageView.ets` and passed the non-proxied `PixelMap` reference to `onOpenFullScreen`.
  - Added `openLightbox()` / `closeLightbox()` helpers to keep state transitions atomic and clear the radial floor wheel before opening the Lightbox.
- **Lightbox Layout & Security Component Hardening (`ThreadDetailPage.ets`):**
  - Moved **Share** (`@kit.ShareKit` `systemShare`) and native **`SaveButton`** (`photoAccessHelper.createAsset`) into a dedicated bottom action bar (`height(40)`, `fontSize(14)`, `iconSize(16)`, `padding({ left: 16, right: 16, top: 8, bottom: 8 })`) so `SaveButton` satisfies HarmonyOS security-component style constraints and is never truncated or squeezed into the top bar.
  - Removed the outer `Column.onClick()` dismiss handler so taps in the top/bottom bars cannot accidentally dismiss the Lightbox; tapping the center image stage closes it cleanly.
  - Switched `fileIo.openSync()` to `OpenMode.READ_WRITE` for both `SaveButton` gallery asset writes and temporary share files, added `label: 'IMAGE'` to `systemShare.SharedData`, and logged `SaveButton` authorization failure result/error codes.
- **Static Audit Guard (`verify_mvp_release.js`):**
  - Added a static rule forbidding `@State`/`@Link`/`@Prop`/`@ObjectLink`/`@Provide`/`@Consume` from wrapping `ArrayBuffer`, `Uint8Array`, `Int8Array`, `DataView`, or `ImageSource`.
  - `verify_mvp_release.js`: `PASS` (`134` files, `0` secrets, `72` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `338` string keys matched across `5` locales).
- **Build & Deployment:**
  - `hvigorw.bat assembleHap`: `BUILD SUCCESSFUL in 10 s 453 ms`.
  - Installed `entry-default-signed.hap` on physical phone `5MT0226127005615` (`install bundle successfully.`).
  - Installed `entry-default-unsigned.hap` on `Mate 90 Pro` Emulator (`127.0.0.1:5555`) and launched `EntryAbility` with zero crashes in `faultlogger`/`hilog`. Emulator session is logged out (guest cookie redirecting `/home` to IAAA login), so live inline image tapping must be verified on the authenticated phone.

### Technical decisions
- **Never store binary buffers or native handles in ArkUI V1 `@State` decorators:** Always hold `ArrayBuffer` / typed arrays / `ImageSource` in plain `private` fields and expose only primitive flags (e.g., `lightboxHasBytes: boolean`) to trigger UI updates.
- **Do not rely on `outer.onClick()` around `SaveButton`:** Keep action bars click-absorbing (`onClick(() => {})`) and dismiss strictly on the image stage.

### Problems / blockers
- Physical phone `/data/log/faultlog/faultlogger/` is permission-denied via non-root `hdc`, and the earlier crash had rotated out of `hilog`.
- `Mate 90 Pro` Emulator is not signed in to PKU IAAA, so live thread image tapping could not be exercised automatically on the Emulator.

### Next steps
- User taps an inline image on `5MT0226127005615` to verify the Lightbox opens cleanly, the bottom **Share** and **Save Image** (`SaveButton`) controls work, and reports whether anything else needs adjustment.

### Files changed
- `entry/src/main/ets/views/ThreadDetailPage.ets` — non-proxied `lightboxBytes`/`lightboxUrl`, `lightboxHasBytes`, `openLightbox`/`closeLightbox`, bottom action bar, `READ_WRITE` file mode, `SaveButton` error logging.
- `entry/src/main/ets/views/AuthenticatedImageView.ets` — non-proxied `rawPixelMap` passed to lightbox callback.
- `DEVLOG.md` — documented crash fix and verification status.

### Open questions
- None.

---

## 2026-12-27 — Phase 3 M3.2: Enhanced Offline Reading & Power-Reader Features

### Date
2026-12-27

### Goal
- Implement Phase 3 M3.2 power-reader capabilities: explicit Save Thread Offline (snapshot + images), Reading History with last-read floor resume, Jump-to-Floor navigator, ASCII/monospace typography toggle, native Lightbox Save & Share, and `https://bbs.pku.edu.cn` deep links.

### Completed
- **Core Models & Deep-Link Parser (`common_core`):**
  - Added `OfflineThreadRecord`, `ReadingHistoryRecord`, `DeepLinkKind`, `DeepLinkTarget` in `BbsModels.ets`.
  - Added `APP_STORAGE_OFFLINE_VERSION`, `APP_STORAGE_HISTORY_VERSION`, `APP_STORAGE_PENDING_DEEP_LINK` in `Breakpoint.ets`.
  - Created `DeepLinkParser.ets` (strictly `https://bbs.pku.edu.cn` `/topics/`, `/posts/`, `/boards/`, rejecting reserved slugs and external hosts; 12/12 offline test cases passing).
- **Offline Storage & History Stores (`common_storage`):**
  - Created `OfflineThreadsStore.ets` (`pkubbs_offline_threads.db`), `ReadingHistoryStore.ets` (`pkubbs_reading_history.db`, bounded to 200 rows), and `OfflineMediaStore.ets` (`<filesDir>/offline_media/<hash>.bin` via `@kit.CoreFileKit`, guaranteed fd closing).
- **App Wiring & Deep Links (`entry`):**
  - Wired all 3 stores and version bumpers in `AppServices.ets` and `EntryAbility.ets` (plus `onNewWant` and `captureDeepLink`).
  - Added `ohos.want.action.viewData` / `entity.system.browsable` deep-link skill in `module.json5` (zero broad storage/media permissions requested).
  - Updated `Index.ets` to consume pending deep links after bootstrap, disclaimer, and authentication gates.
  - Updated `AuthenticatedImageView.ets` to check `OfflineMediaStore` before network and pass `(pm, label, imageUrl, rawBytes)` to the lightbox.
- **Thread Reader & Favorites Upgrades (`ThreadDetailPage.ets`, `FavoritesView.ets`):**
  - Migrated `ThreadDetailPage` body from `Scroll` to virtualized `List` with `ListScroller`, `bottom: 0` padding, and `96vp` transparent spacer.
  - Added utility strip in Title Card: **Save Offline / Saved**, **Jump to Floor** (opaque modal with OP / Bottom / Floor # / Page #), **ASCII / Monospace** toggle, and existing **Translate** toggle.
  - Added offline-first load (zero network calls when saved offline), dismissible **Resume at Floor N** banner, and debounced `onScrollIndex` reading progress persistence.
  - Added native `SaveButton` (`photoAccessHelper.createAsset` + `fileIo`, zero broad permissions) and Share button (`@kit.ShareKit` `systemShare` + `fileUri` + `uniformTypeDescriptor`) in the full-screen Lightbox.
  - Upgraded `FavoritesView` to 4 top segments: **Server**, **Local** (with inline Threads/Boards sub-toggle), **Offline**, and **History** (with Clear History).
- **Localization & Verification:**
  - Synced 30 new M3.2 string keys identically across all 5 locales (`base`, `zh_CN`, `en_US`, `ko_KR`, `ja_JP` → `338` total matching keys).
  - `verify_mvp_release.js`: `PASS` (`134` files, `0` secrets, `72` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `338` string keys matched across `5` locales).
  - `hvigorw.bat assembleHap`: `BUILD SUCCESSFUL in 15 s 152 ms`.

### Technical decisions
- **Use HarmonyOS `SaveButton` security control** instead of requesting `ohos.permission.WRITE_IMAGEVIDEO` in `module.json5` (ArkTS compiler emits an expected static warning on `createAsset`, scoped at runtime by the `SaveButton` temporary grant).
- **Offline media cleanup on unsave/delete** removes the thread's image binaries from `offline_media` to prevent orphaned disk usage.
- **Offline-first open** serves saved snapshots with zero network calls; manual Refresh button remains available to pull live updates.

### Problems / blockers
- None.

### Next steps
- User tests M3.2 features on `5MT0226127005615` (Save Offline + Airplane Mode open, History resume banner, Jump modal, Monospace toggle, Lightbox Save/Share, `bbs.pku.edu.cn` deep links).
- Next milestone per `ROADMAP.md`: **M3.3 HarmonyOS Pad, 2-in-1 & PC Adaptation**.

### Files changed
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `layout/Breakpoint.ets`, `url/DeepLinkParser.ets`, `Index.ets`
- `commons/common_storage/src/main/ets/rdb/OfflineThreadsStore.ets`, `rdb/ReadingHistoryStore.ets`, `file/OfflineMediaStore.ets`, `Index.ets`
- `entry/src/main/module.json5`, `ets/services/AppServices.ets`, `ets/entryability/EntryAbility.ets`, `ets/pages/Index.ets`
- `entry/src/main/ets/views/AuthenticatedImageView.ets`, `ets/views/ThreadDetailPage.ets`, `ets/views/FavoritesView.ets`
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` (338 matched keys)
- `ROADMAP.md`, `DEVLOG.md`

### Open questions
- None.

---

## 2026-12-27 — M3.1 Follow-Up: System Language Reset Fix, Free Online Translator (MyMemory) & Full Board/Zone Localization

### Date
2026-12-27

### Goal
- Fix switching language back to `Follow System` (`default`) not restoring the device's system language.
- Provide a built-in free online translation engine (zero API key required) alongside the optional OpenAI-compatible API.
- Automatically translate PKU BBS zone categories (`学部院系`, `组织机构`, `社团群体`, `兴趣天地`, `休闲娱乐`, `多彩生活`, etc.) and board names across ZH / EN / KO / JA.

### Completed
- **System Language Reset Fix (`Breakpoint.ets`, `EntryAbility.ets`, `SettingsView.ets`):**
  - `EntryAbility` now always invokes `i18n.System.setAppPreferredLanguage(appLang === SYSTEM ? 'default' : appLang)` on cold start so OS clears stale overrides.
  - `SettingsView.applyLanguage()` now calls `i18n.System.setAppPreferredLanguage('default')` + `applicationContext.setLanguage(sysTag)` when reverting to `Follow System` (and `setLanguage(lang)` when selecting explicit locales), updating `APP_STORAGE_EFFECTIVE_LANG` and bumping `APP_STORAGE_BOARD_LOCALE_VERSION` so live UI switches immediately.
- **Built-In Free Online Translator (`MyMemoryTranslationProvider.ets`, `CompositeTranslationProvider.ets`, `BbsHttpClient.ets`):**
  - Added cookie-free HTTPS `getText()` to `UnauthenticatedHttpClient`.
  - Added `MyMemoryTranslationProvider` (default `FREE_ONLINE` engine, zero API key needed, auto-chunks >340 chars, caches every result in ArkData RDB `TranslationCacheStore`).
  - Added `CompositeTranslationProvider` toggling cleanly between `Free Online (No Key)` and `OpenAI-Compatible` inside `SettingsView` (API key fields hidden when Free Online is active).
- **Full Board & Zone Localization (`BoardLocaleService.ets`):**
  - Built curated offline dictionaries covering 18 zone category names (all 6 live PKU BBS zones verified) and 140+ official PKU schools/departments/boards across EN / KO / JA (all CJK literals `\uXXXX`-escaped).
  - Added automatic, throttled background translation via MyMemory + permanent RDB caching (`board_loc:<lang>:`) for any unmapped boards/zones (`TranslationCacheStore.getByPrefix()`).
  - Wired `BoardLocaleService` across `TopTenView`, `BoardsView` (including multilingual search), `BoardThreadsPage`, `ThreadDetailPage`, `FavoritesView`, `SearchPage`, and `ComposePage`.
  - Synced 4 new provider strings across all 5 locales (`308` total matching keys).

### Technical decisions
- **Never call `appContext.setLanguage()` on cold start in `SYSTEM` mode:** Preserves OS automatic locale-change callbacks while still snapping back immediately when toggled interactively in Settings.
- **Curated offline dictionary + polite background fallback:** Gives zero-latency accurate official PKU school names while handling any unmapped boards without flooding MyMemory.

### Problems / blockers
- None.

### Next steps
- User verifies `Follow System` reset, free online translation, and EN/KO/JA zone/board names on `5MT0226127005615`, then picks the next Phase 3 milestone (`M3.2`–`M3.5`).

### Files changed
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `Index.ets` — `TranslationProviderKind`, `AppLocaleHelper`, new AppStorage keys.
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets`, `rdb/TranslationCacheStore.ets` — provider preference & `getByPrefix()`.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — cookie-free HTTPS `getText()` on `UnauthenticatedHttpClient`.
- `data/bbs_datasource/src/main/ets/translation/MyMemoryTranslationProvider.ets`, `CompositeTranslationProvider.ets`, `i18n/BoardLocaleService.ets`, `Index.ets` — free online translator + board/zone localization engine.
- `entry/src/main/ets/services/AppServices.ets`, `entryability/EntryAbility.ets`, `views/SettingsView.ets` — language reset fix & provider switcher UI.
- `entry/src/main/ets/views/TopTenView.ets`, `BoardsView.ets`, `BoardThreadsPage.ets`, `ThreadDetailPage.ets`, `FavoritesView.ets`, `SearchPage.ets`, `ComposePage.ets` — reactive board & zone localization.
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` — 308 synced keys across 5 locales.
- `DEVLOG.md` — recorded this update.

### Open questions
- None.

---

## 2026-12-27 — Glass Revert + Phase 3 M3.1 Multilingual UI (EN/KO/JA) & Pluggable Content Translation

### Date
2026-12-27

### Goal
- Revert the overly transparent `ImmersiveMaterial` glass surface back to the previous frosted `BlurStyle.COMPONENT_THICK` styling (keeping the tap-anchored pie-sector wheel and full-floor tap zone).
- Implement **Phase 3 M3.1**: full `en_US`, `ko_KR`, and `ja_JP` UI localizations with in-app `@kit.LocalizationKit` language switcher + pluggable cookie-free OpenAI-compatible content translation backed by `@kit.AssetStoreKit` and ArkData RDB cache.

### Completed
- **Glass Surface Revert (`module.json5`, `GlassSurfaceHelper.ets`, `Index.ets`, `FloorActionWheelOverlay.ets`, `ThreadDetailPage.ets`):**
  - Removed `ohos.arkui.UIMaterial.state` metadata and `systemMaterial` calls; restored frosted `$r('app.color.glass_dock_bg')` / `$r('app.color.glass_wheel_bg')` + device-gated `BlurStyle.COMPONENT_THICK` + `#73000000` wheel scrim.
  - Preserved tap-anchored `228×228vp` pie-sector wheel coordinates, transparent sector icons with Canvas radial dividers, and full-floor tap zone.
- **M3.1 Core, Storage & Cookie-Free Networking:**
  - Added `AppLanguage` enum and `APP_STORAGE_APP_LANGUAGE` / `APP_STORAGE_TRANSLATION_*` keys in `common_core`.
  - Created `AssetSecretStore.ets` (`@kit.AssetStoreKit` hardware-backed secret store; never logs keys or lengths).
  - Created `TranslationCacheStore.ets` (`pkubbs_translation_cache.db`, ArkData RDB with `ResultSet.close()` in `finally`).
  - Added non-secret language/translation getters & setters to `AppPreferencesStore.ets`.
  - Added cookie-free HTTPS-only `postJson()` to `UnauthenticatedHttpClient` in `BbsHttpClient.ets` (zero reference to `SessionCookieManager`).
  - Created `OpenAiCompatibleTranslationProvider.ets` implementing `TranslationProvider` (FNV-1a cache key, RDB cache lookup/store, `AssetSecretStore` key retrieval, HTTPS `/chat/completions`).
  - Wired `AppServices` and `EntryAbility` startup bootstrap (`i18n.System.setAppPreferredLanguage` + translation config sync).
- **M3.1 Multilingual Resources & UI:**
  - Created full 304-key `string.json` translations for `en_US`, `ko_KR`, and `ja_JP`, synced identically with `base` and `zh_CN`.
  - Added **Interface Language** switcher (`System` / `中文` / `English` / `한국어` / `日本語`) and **Content Translation (OpenAI-Compatible)** configuration card in `SettingsView.ets` (opt-in toggle, target language, Base URL, model, API key stored in `AssetStoreKit`, clear key, cache count & clear, cookie-isolation note).
  - Added on-demand **Translate / Show Original** toggle in `ThreadDetailPage.ets` title card (visible only when translation is enabled and configured).
- **Verification & Deployment:**
  - Extended `verify_mvp_release.js` to validate 5-locale string parity: `PASS` (`127` files, `0` secrets, `65` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `304` string keys matched across `5` locales).

### Technical decisions
- **Strict cookie isolation:** Translation requests run exclusively on `UnauthenticatedHttpClient`, never touching PKU BBS session cookies.
- **Hardware-backed key storage:** API keys are stored solely in `@kit.AssetStoreKit`, never in `Preferences`, `AppStorage`, or RDB, and cleared from the UI input immediately on save.

### Problems / blockers
- None after replacing `AppErrorCode.PARSE_FAILED` with `AppErrorCode.UNKNOWN`.

### Next steps
- User verifies restored frosted glass dock/wheel, tests language switching (`en`/`ko`/`ja`) and optional OpenAI-compatible translation on `5MT0226127005615`, then picks the next Phase 3 milestone (`M3.2` offline packs, `M3.3` Pad/2-in-1/PC, `M3.4` Service Cards, or `M3.5` rich Markdown→HTML composer).

### Files changed
- `entry/src/main/module.json5`, `commons/common_ui/src/main/ets/theme/GlassSurfaceHelper.ets`, `entry/src/main/pages/Index.ets`, `entry/src/main/ets/views/FloorActionWheelOverlay.ets`, `entry/src/main/ets/views/ThreadDetailPage.ets` — reverted glass to frosted style + added on-demand thread translation UI.
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `commons/common_core/Index.ets` — `AppLanguage` + translation AppStorage keys.
- `commons/common_storage/src/main/ets/asset/AssetSecretStore.ets`, `rdb/TranslationCacheStore.ets`, `preferences/AppPreferencesStore.ets`, `Index.ets` — AssetStoreKit, RDB translation cache, preferences.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — cookie-free HTTPS `postJson()` on `UnauthenticatedHttpClient`.
- `data/bbs_datasource/src/main/ets/translation/OpenAiCompatibleTranslationProvider.ets`, `Index.ets` — pluggable OpenAI-compatible translator.
- `entry/src/main/ets/services/AppServices.ets`, `entry/src/main/ets/entryability/EntryAbility.ets` — startup language & translation wiring.
- `entry/src/main/resources/{base,zh_CN,en_US,ko_KR,ja_JP}/element/string.json` — 304 synced keys across 5 locales.
- `entry/src/main/ets/views/SettingsView.ets` — Language switcher & Content Translation configuration UI.
- `ROADMAP.md`, `DEVLOG.md` — recorded M3.1 completion.

### Open questions
- None.

---

## 2026-12-27 — HarmonyOS 7.0 Fluid Glass (`uiMaterial.ImmersiveMaterial`), Tap-Anchored Pie-Sector Wheel & Full-Floor Tap

### Date
2026-12-27

### Goal
- Replace opaque-tinted `BlurStyle` surfaces with authentic HarmonyOS 7.0 Fluid Glass (`uiMaterial.ImmersiveMaterial` + API 20–25 `backgroundEffect` fallback), anchor the 6-action wheel where the user tapped with transparent icons inside pie sectors, and fix `copyOption` swallowing single taps on comment text.

### Completed
- **Authentic HarmonyOS 7.0 Fluid Glass (`module.json5`, `GlassSurfaceHelper.ets`, `color.json`, `Index.ets`, `ThreadDetailPage.ets`):**
  - Enabled `"ohos.arkui.UIMaterial.state": "enable"` metadata in `entry/src/main/module.json5`.
  - Upgraded `GlassSurfaceHelper.ets` to use `uiMaterial.ImmersiveMaterial` (`ImmersiveStyle.THIN`, `applyShadow: true`, `interactive: true`, `lightEffect: {}`) on API 26+ physical devices (`SGT-AL10` verified API 26 / HarmonyOS `7.0.0.130`), `backgroundEffect` (`radius: 36, saturation: 1.8, brightness: 1.15`) on API 20–25 phones, and flat translucent fallback on non-Vulkan Windows emulators.
  - Set `.backgroundColor(Color.Transparent)` on all live-glass surfaces (bottom capsule dock, floating `写回复...` pill, radial wheel, floor context pill) so opaque tints never block refraction.
- **Tap-Anchored Fluid Glass Pie-Sector Wheel (`FloorActionWheelOverlay.ets`):**
  - Anchors wheel center `(cx, cy)` to tap coordinates `(anchorX, anchorY)`, gently clamped to keep full `228×228vp` circular geometry inside viewport bounds without squishing sectors.
  - Removed nested circular button badges around icons; added a transparent `Canvas` drawing 6 hairline radial dividers (`30°, 90°, 150°, 210°, 270°, 330°`) + inner `24vp` hub ring, with transparent icons directly inside each pie sector.
  - Lightened scrim to `#40000000` so thread content behind the glass remains bright enough to refract visibly.
- **Full-Floor Tap Zone (`ThreadDetailPage.ets`):**
  - Tracked root `Stack` area via `onAreaChange` to convert `ClickEvent.windowX/windowY` into local wheel anchor coordinates.
  - Attached `.onClick` to body `Text` (alongside `.copyOption(CopyOptions.LocalDevice)`), quote `Column`, and quote `Text` so tapping anywhere on the floor card opens the wheel while preserving long-press copy and image lightbox taps.
- **Verification & Deployment:**
  - `verify_mvp_release.js` PASS (`121` files, `0` secrets, `62` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `273` string keys matched).
  - `hvigorw.bat assembleHap` `BUILD SUCCESSFUL in 11 s 354 ms`.

### Technical decisions
- **Soft edge clamping over sector squishing:** Preserves 60° compass muscle memory and full circular refraction when tapping near screen edges.
- **Runtime API 26 gate (`supportsImmersiveGlass()`):** Uses `uiMaterial.ImmersiveMaterial` cleanly on HarmonyOS 7.0 (`SGT-AL10`) while remaining safe on `compatibleSdkVersion: 6.0.0(20)`.

### Problems / blockers
- None.

### Next steps
- User verifies authentic Fluid Glass refraction on the dock, reply pill, and tap-anchored pie-sector wheel on `5MT0226127005615`, then proceeds to **M3.1 (EN/KO/JA UI + Pluggable OpenAI-Compatible Content Translation)**.

### Files changed
- `entry/src/main/module.json5` — enabled `ohos.arkui.UIMaterial.state`.
- `commons/common_ui/src/main/ets/theme/GlassSurfaceHelper.ets` — added `ImmersiveMaterial` & `backgroundEffect` helpers.
- `entry/src/main/resources/{base,dark}/element/color.json` — added translucent `glass_dock_tint`.
- `entry/src/main/ets/pages/Index.ets` — applied true Fluid Glass to bottom capsule dock.
- `entry/src/main/ets/views/FloorActionWheelOverlay.ets` — tap-anchored Fluid Glass pie-sector wheel with radial dividers and transparent icons.
- `entry/src/main/ets/views/ThreadDetailPage.ets` — full-floor tap anchor (`onAreaChange` + text/quote `onClick`) and true Fluid Glass reply pill.
- `DEVLOG.md` — recorded this update.

### Open questions
- None.

---

## 2026-12-27 — HarmonyOS 6/7 Fluid Glass UI Polish (#1–#6), Quote Parser Fix & 6-Action Radial Wheel

### Date
2026-12-27

### Goal
- Deliver Batch 1 of the approved redesign ahead of M3.1: remove the Board FAB black cutoff band, add combined Like/Dislike status pill, move Thread OP/All & Flat/Tree switches into the top bar (removing top-bar Open in Browser), fix quoted master-floor text parsing, implement the frosted glass 6-action radial wheel wired to verified PKU BBS endpoints, and introduce the HarmonyOS 6/7 floating frosted/fluid glass capsule navigator.

### Completed
- **Floor-Action API Spike (`docs/spikes/03-write-and-notifications-spike.md`):**
  - Verified strictly via GET-only inspection of public Nuxt chunks (`DvSSvBPe.js`, `BEwz2RZe.js`, `DiNdhBwt.js`, `B_1BWyBz.js`): `POST /api/posts/<id>/reaction`, `GET /api/reports/categories`, `POST /api/reports`, `POST /api/posts/<id>/reprint`, `GET/POST /api/corpus/nodes`, and `ReadingQuote` (`{ postId, author, lines[], html?, notice? }`).
- **Core, Network, Parser & Repository:**
  - Extended `PostFloor` (`postTitle`, `userReaction`, `canReact`, `showReactions`) and added `PostReactionResult`, `ReportCategory`, `CorpusDirectory` in `BbsModels.ets`.
  - Upgraded `ThreadDetailParser.ets` to split embedded `reading-quote` / `<blockquote>` / `quotehead` HTML and Unicode-escaped plain-text quote markers (`在 ta 的帖子中提到：`, `【 在 ... 的大作中提到: 】`) out of `bodyText` into `quotedText`, read `quote.lines`, and map `quote.postId` → `parentPostId` for Tree Mode.
  - Added cookie-bearing `BbsHttpClient.getJson()` and zero-auto-retry repository methods (`reactToPost`, `getReportCategories`, `reportPost`, `reprintPost`, `getCorpusDirectories`, `addPostToCorpus`); bumped cache prefix to `thread:v4:`.
- **Fluid Glass Design & Radial Wheel (`common_ui`, `entry`):**
  - Created `GlassSurfaceHelper.ets` (enables live `BlurStyle.COMPONENT_THICK` on physical Vulkan devices while keeping `BlurStyle.NONE` on emulators).
  - Added matching Light/Dark glass tokens (`glass_dock_bg`, `glass_dock_border`, `glass_wheel_bg`, `glass_wheel_item`) and 28 new synced string keys (`273` total in `base` and `zh_CN`).
  - Fixed Board FAB black cutoff box (`BoardThreadsPage.ets`: `bottom: 0` viewport padding + transparent `96vp` spacer `ListItem`).
  - Added floating frosted glass capsule bottom dock in `Index.ets` (`barHeight(0)` + `Stack` + `96vp` inner padding across `TopTenView`, `BoardsView`, `FavoritesView`, `SettingsView`).
  - Created `FloorActionWheelOverlay.ets` (6-sector radial wheel: `点赞 / 点踩 / 举报 / 回复 / 转载 / 收入文集`) and updated `ThreadDetailPage.ets` (4 top-bar icons, clean title card, combined `👍 N | 👎 M` pill, quote separation suppressed on nested tree nodes, tap-floor-to-wheel preserving long-press copy & lightbox, opaque Report/Reprint/Corpus modals, floating glass `写回复...` pill).
- **Verification & Deployment:**
  - `verify_mvp_release.js` PASS (`121` files, `0` secrets, `62` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `273` string keys matched).
  - Offline regex check verified modern & legacy quote marker splitting and author extraction.
  - `hvigorw.bat assembleHap` `BUILD SUCCESSFUL in 9 s 883 ms`.

### Technical decisions
- **Device-gated `backgroundBlurStyle`:** Physical HarmonyOS 7.0 devices render real-time frosted/fluid glass while non-Vulkan Windows emulators remain artifact-free.
- **Tap-floor → 6-action wheel:** Preserves native HarmonyOS long-press text selection/copy and child image lightbox taps with zero gesture conflict.
- **Unicode-escaped protocol regexes:** Keeps `verify_mvp_release.js` strictly enforcing zero literal Chinese inside `.ets` files.

### Problems / blockers
- None.

### Next steps
- Proceed to **Batch 2 — M3.1 Multilingual UI (`en_US` / `ko_KR` / `ja_JP`) & Pluggable Content Translation** (user-configured OpenAI-compatible API key in `AssetStoreKit` + cookie-free `UnauthenticatedHttpClient` + local RDB translation cache).

### Files changed
- `docs/spikes/03-write-and-notifications-spike.md` — documented verified floor-action & `ReadingQuote` contracts.
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `commons/common_core/Index.ets` — extended `PostFloor` + action DTOs.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — added `getJson()`.
- `data/bbs_datasource/src/main/ets/parser/ThreadDetailParser.ets` — fixed quote extraction, `quote.lines`, `quote.postId`, reaction fields.
- `data/bbs_datasource/src/main/ets/repository/PkuBbsRepository.ets` — bumped to `thread:v4:`, added 6 floor-action APIs.
- `commons/common_ui/src/main/ets/theme/GlassSurfaceHelper.ets`, `commons/common_ui/Index.ets` — device-gated live blur helper.
- `entry/src/main/resources/{base,dark}/element/color.json` & `{base,zh_CN}/element/string.json` — glass tokens & 28 synced strings.
- `entry/src/main/ets/pages/Index.ets`, `TopTenView.ets`, `BoardsView.ets`, `FavoritesView.ets`, `SettingsView.ets` — floating frosted glass capsule dock.
- `entry/src/main/ets/views/BoardThreadsPage.ets` — removed FAB bottom black box with edge-to-edge scrolling.
- `entry/src/main/ets/views/FloorActionWheelOverlay.ets`, `ThreadDetailPage.ets` — 6-action radial wheel, Like/Dislike pill, top-bar icons, clean quotes, opaque modals, floating reply pill.
- `DEVLOG.md` — recorded this milestone.

### Open questions
- None.

---

## 2026-12-26 — M2.2 UX Refinements, Dark-Mode Confirm Fix & Rich Editor Roadmap

### Date
2026-12-26

### Goal
- Apply all 4 user feedback items from M2.2 real-device testing: board top-bar icon switches + bottom-right compose FAB, Dark Mode confirm modal transparency fix, tap-floor-to-reply interaction, and roadmap tracking for a future rich Markdown-to-BBS-HTML composer.

### Completed
- **Board Header Icons & Compose FAB (`BoardThreadsPage.ets`):**
  - Replaced the two capsule toggle cards (`按时间 / 按热度` + `连续流 / 分页`) with two circular icon buttons in the top bar (left of Star & Refresh): Time/Hot (`sys.symbol.clock` / `sys.symbol.flame_fill`) and Continuous/Split (`sys.symbol.list_bullet` / `sys.symbol.rectangle_split_1x2`).
  - Added a slim 1-line transparent status caption showing the active sort/feed mode and loaded count/page.
  - Moved **Post a New Thread (`发帖`)** to a bottom-right `56×56vp` floating action button (`sys.symbol.square_and_pencil`) inside a `Stack({ alignContent: Alignment.BottomEnd })` and increased `List` bottom padding to `92vp`.
- **Dark Mode Confirm Modal Fix (`ComposePage.ets`):**
  - Replaced semi-transparent `$r('sys.color.comp_background_list_card')` with opaque `$r('app.color.bg_surface')` (`#FFFFFF` Light / `#1A1F29` Dark) on the `确认发布内容` modal card, added subtle `0.5vp` divider border & elevation shadow, darkened scrim to `#A6000000`, and made scrim/card absorb clicks cleanly.
- **Tap-Floor-to-Reply (`ThreadDetailPage.ets`):**
  - Removed the repetitive small `回复` capsule pill from every floor header and wired floor-card `.onClick` directly to `openReplyCompose(item.floor)` (preserving image tap → lightbox and text long-press → copy).
- **Rich Markdown-to-BBS-HTML Roadmap (`PRD.md`, `ROADMAP.md`):**
  - Added P2 / `FR-14` (`PRD.md`) and **M3.5** (`ROADMAP.md`) covering bold, italic, underline, text/background colors, blockquotes, code blocks, LaTeX/math (`TeX`/`Σ`), and inline image uploads (`POST /api/attachments`).
- **Verification & Deployment:**
  - `verify_mvp_release.js` PASS (`119` files, `0` secrets, `60` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `245` string keys matched).
  - `hvigorw.bat assembleHap` `BUILD SUCCESSFUL in 10 s 837 ms`.

### Technical decisions
- Used `$r('app.color.bg_surface')` for modal dialogs because HarmonyOS Dark Mode renders `sys.color.comp_background_list_card` semi-transparently over scrims.
- Kept the bottom `写回复...` bar in `ThreadDetailPage.ets` for top-level thread replies while tapping any floor replies specifically to that floor.

### Problems / blockers
- None.

### Next steps
- User verifies the 3 UI/UX updates on physical phone (`5MT0226127005615`) in both Light and Dark modes, then decides next milestone (e.g., Phase 3 `M3.1`–`M3.5`).

### Files changed
- `entry/src/main/ets/views/BoardThreadsPage.ets` — top-bar sort/feed icons, slim status caption, bottom-right compose FAB.
- `entry/src/main/ets/views/ComposePage.ets` — opaque Dark Mode confirm modal card and click-absorbing scrim.
- `entry/src/main/ets/views/ThreadDetailPage.ets` — removed per-floor `回复` pills; enabled tap-floor-to-reply.
- `PRD.md`, `ROADMAP.md` — recorded Rich Markdown-to-BBS-HTML Composer (`FR-14`, `M3.5`).
- `DEVLOG.md` — recorded this iteration.

### Open questions
- None.

---

## 2026-12-26 — Phase 2 M2.2 Compose Thread, Reply, RDB Drafts & Server Favorite Sync

### Date
2026-12-26

### Goal
- With explicit user approval, inspect public frontend Nuxt chunks (`D9V0vtgD.js`, `Bio7zReh.js`, `CfgcJJPS.js`, `CarYcOkm.js`) to confirm exact `PostForm` JSON schemas and validation rules.
- Implement **Phase 2 M2.2**: New Thread & Reply composer, local ArkData RDB draft auto-save, in-memory `x-csrf-token`, explicit preview/confirm overlay, **0 automatic retries on POST**, and best-effort server favorite toggle sync.

### Completed
- **Verified `PostForm` Contracts (updated `docs/spikes/03-write-and-notifications-spike.md`):**
  - `POST /api/boards/<slug>/topics` & `POST /api/topics/<topicId>/replies` with `{ title, html, parentPostId?, mediaIds: [], keepAttachmentIds: [], signature: "none", notifyReplies, anonymous, noReply?, submissionKey }`.
  - `titleMax: 48` (24 CJK / 48 ASCII weighted), `bodyMax: 40000`, `submissionKey` = 32-char random hex, `Re: ` prefix rule, `x-csrf-token` header, `401` on expired session.
- **Core, Storage & Network:**
  - Extended `BoardInfo`, `PostFloor`, `ThreadDetailPage` and added `ComposeDraftRecord`, `CreateTopicRequest`, `CreateReplyRequest`, `PublishPostResult`, `APP_STORAGE_FEED_REFRESH_VERSION` in `common_core`.
  - Created `DraftsStore.ets` (`pkubbs_drafts.db`, ArkData RDB with `ResultSet.close()` in `finally`).
  - Added in-memory-only `csrfToken` (`setCsrfToken`/`hasCsrfToken`, cleared on logout/cache clear, never logged or persisted) and single-attempt `postJson()` (**0 auto-retries**) in `BbsHttpClient.ets`.
- **Datasource & Repository:**
  - Created `ComposeFormatUtil.ets` (`computeTitleWidth`, `formatReplyTitle`, `plainTextToBbsHtml`, `@kit.CryptoArchitectureKit` `generateSubmissionKey`, `extractCsrfTokenFromHtml`).
  - Parsed `readOnly`/`anonymous` in `BoardThreadListParser.ets` and `topicId`/`locked`/`noReply`/`canReply`/`boardAnonymous` in `ThreadDetailParser.ets`.
  - Added automatic CSRF sync + `toggleServerFavoriteBoard()`, `createTopic()`, and `createReply()` in `PkuBbsRepository.ets`.
- **Native HarmonyOS UI (`entry`):**
  - Created `ComposePage.ets` (draft restore/auto-save/clear, optional quoted-floor toggle, live `x / 24 字` counter, `TextArea` body, board-gated `匿名`/`不可回复`/`回复提醒` toggles, site-rules reminder, explicit **Preview & Confirm** modal overlay, session-expiry recovery preserving draft).
  - Wired **发帖** button + server favorite sync in `BoardThreadsPage.ets`, per-floor **回复** + bottom **写回复...** bar in `ThreadDetailPage.ets`, and `ROUTE_COMPOSE` in `pages/Index.ets`.
  - Cleared `draftsStore` on logout in `SettingsView.ets` and `SpikeDiagnosticsView.ets`.
  - Added 33 externalized string keys identically in `base` and `zh_CN` (`245` total).

### Technical decisions
- **Zero auto-retries on POST + idempotent `submissionKey` reused across draft saves:** Prevents duplicate posts on flaky networks.
- **In-memory-only CSRF token:** Never persisted to disk or logged; refreshed seamlessly on demand from `/home` if missing.
- **No autonomous live POST tests:** Automated verification stops at the Preview/Confirm modal so the user controls any real publish.

### Problems / blockers
- None pending build & audit.

### Next steps
1. Run offline audit + unit tests (`ComposeFormatUtil`), build signed & unsigned HAPs, deploy signed HAP to `5MT0226127005615`, and visually verify the Compose UI (without publishing) on Emulator.
2. User performs manual live test (e.g., draft save, Preview/Confirm, optional real test post on a designated board) or chooses Phase 3 (`M3.1` EN/KO/JA + translation, `M3.2` offline packs, `M3.3` Pad/2-in-1/PC, `M3.4` Service Cards).

### Files changed
- `commons/common_core/src/main/ets/{layout/Breakpoint,model/BbsModels}.ets`, `Index.ets` — Write/draft models & refresh key.
- `commons/common_storage/src/main/ets/rdb/DraftsStore.ets`, `Index.ets` — Local ArkData RDB drafts store.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets`, `Index.ets` — In-memory CSRF & single-attempt `postJson()`.
- `data/bbs_datasource/src/main/ets/parser/{ComposeFormatUtil,BoardThreadListParser,ThreadDetailParser}.ets`, `repository/PkuBbsRepository.ets`, `Index.ets` — Formatting, permissions, CSRF sync & write endpoints.
- `entry/src/main/ets/{entryability/EntryAbility,services/AppServices,model/NavRouteParams,pages/Index}.ets`, `views/{ComposePage,BoardThreadsPage,ThreadDetailPage,SettingsView,SpikeDiagnosticsView}.ets`, `resources/{base,zh_CN}/element/string.json` — Complete M2.2 Compose/Reply UI (`245` keys).
- `docs/spikes/03-write-and-notifications-spike.md`, `ROADMAP.md`, `DEVLOG.md` — Updated verified specs & Phase 2 status.

### Open questions
- Optional future M2.x enhancements: image attachment upload (`POST /api/attachments`) and post editing (`POST /api/posts/<id>/revisions`).

---

## 2026-12-26 — Board Continuous Stream, Time/Hot Ranking & Subtitle Deduplication

### Date
2026-12-26

### Goal
- Replace single-page 20-thread board browsing with user-switchable **Continuous Infinite Scroll (`连续流`) / Paged (`分页`)** and **Time (`按时间`) / Hot (`按热度`)** ranking in `BoardThreadsPage`.
- Deduplicate redundant English slug subtitles when the board name already includes the slug (e.g., `跳蚤市场·SecondHand`, `中文系·Chinese`).
- Wait for explicit user approval before reading `D9V0vtgD.js` or `Bio7zReh.js` (public Nuxt JS chunks for M2.2 POST payload schemas).

### Completed
- Added `BoardSortMode` (`TIME` / `HOT`), `BoardFeedMode` (`CONTINUOUS` / `PAGED`), `APP_STORAGE_BOARD_SORT`, and `APP_STORAGE_BOARD_FEED` in `common_core`, persisted via `AppPreferencesStore` and hydrated in `EntryAbility`.
- Rebuilt `BoardThreadsPage.ets` on a virtualized ArkUI `List` with:
  - Reactive `@StorageLink` segmented pills (**按时间 / 按热度** and **连续流 / 分页**) with `200 ms` `animateTo`.
  - Continuous auto-loading via `.onReachEnd()` (`450 ms` debounce) with fallback capsule button.
  - Hot mode stable reply-count ranking + automatic polite warming up to page 3 (~60 recent threads) in Continuous mode and brand-highlighted reply counts.
  - Paged mode **上一页 / N / M / 下一页** navigation scrolling cleanly to top on page change.
- Deduplicated redundant slug subtitles in `BoardsView.ets`, `FavoritesView.ets`, and `BoardThreadsPage.ets` (`!name.toLowerCase().includes(slug.toLowerCase())`).
- Added 10 externalized string keys identically in `base` and `zh_CN` (`212` total).
- **Verification & Deployment:**
  - `verify_mvp_release.js`: **PASS** (`116` files, `0` secrets, `57` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `212` string keys matched).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 12 s 769 ms`**.
  - **Phone (`5MT0226127005615`):** Signed HAP installed cleanly (`install bundle successfully.`).
  - **Emulator (`127.0.0.1:5555`):** Unsigned HAP installed; verified crisp **按时间 / 按热度** & **连续流 / 分页** pill controls, deduplicated `跳蚤市场·SecondHand` title, and clean M2.1 session-expired re-login prompt (zero GPU artifacts). Note: Emulator session expired after fresh login on physical phone; live multi-page scrolling ready to verify on phone.

### Technical decisions
- **Virtualized `List` with `.onReachEnd()` debounce** keeps continuous scrolling memory-safe and prevents runaway/duplicate page requests.
- **Zero inspection of `D9V0vtgD.js` / `Bio7zReh.js`** until user approves.

### Problems / blockers
- Emulator PKU IAAA session expired (expected after signing in on physical phone); user can test live multi-page continuous scrolling & Hot/Time switching directly on their phone.

### Next steps
- Wait for user approval to read public static frontend JS bundles `D9V0vtgD.js` and `Bio7zReh.js` (GET-only) if moving forward to M2.2 Compose/Reply, or prioritize another milestone.

### Files changed
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `Index.ets` — Added `BoardSortMode`, `BoardFeedMode`, and storage keys.
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets` — Added sort/feed mode persistence.
- `entry/src/main/ets/entryability/EntryAbility.ets` — Hydrated sort/feed preferences.
- `entry/src/main/ets/views/{BoardThreadsPage,BoardsView,FavoritesView}.ets`, `resources/{base,zh_CN}/element/string.json` — Shipped continuous stream, Time/Hot & Continuous/Paged switches, and subtitle deduplication (`212` keys).
- `DEVLOG.md` — Logged this update.

### Open questions
- Whether user approves read-only inspection of `D9V0vtgD.js` and `Bio7zReh.js` for M2.2 Compose/Reply.

---

## 2026-12-26 — Bug 1/2 Fixes, Phase 2 M2.1 (Profile & Re-Auth), M2.3 (Favorites & Notifications) & M2.0b Spike

### Date
2026-12-26

### Goal
- Fix Bug 1 (cold-start WebView login flash when already authenticated) and Bug 2 (board search missing non-featured boards like `中文` / `数学`).
- Ship Phase 2 **M2.1** (read-only Account Profile + non-destructive in-context re-auth overlay) and **M2.3** (Server Favorites `/favorites` sync + `/notifications` reader & unread badge).
- Run **M2.0b** (strictly GET-only targeted `/_nuxt/*.js` chunk scan) to lock exact API paths, CSRF header, favorite toggle, and attachment upload contracts before M2.2.

### Completed
- **Bug 1 Fix (Zero Login Flash):** Added `APP_STORAGE_BOOTSTRAP_READY` + `LaunchSplash()` gate in `EntryAbility` & `pages/Index.ets`, distinguished `VerifySessionOutcome` (`authenticated` / `unauthenticated` / `network_error`), and persisted `had_verified_session` for offline resume into cached content.
- **Bug 2 Fix (Full All-Zones Board Search):** Added 24h persistent all-zones index (`boards:index:v1`, `ensureAllBoardsIndex()` with progressive zone updates and non-clobbering `mergeBoardListsNonClobbering()`), plus **在全部版区中搜索** fallback in `BoardsView` & `SearchPage`. Verified live on Emulator: **`214/214`** boards across all 6 zones with 100% Chinese names (`39/39`, `40/40`, `74/74`, `32/32`, `12/12`, `17/17`); searching `中文` returns **`中文系·Chinese`**.
- **M2.1 (Account Profile & Re-Auth):** Created `UserProfileParser.ets` (zero extra startup HTTP calls via `peekPrefetchedHomeHtml()`), added native Profile Card (avatar + nickname + verified pill + level + post count + refresh) in `SettingsView`, and switched re-auth in `Index.ets` to an in-context `Stack` overlay (`isReAuthModal` with close button) preserving `NavPathStack`.
- **M2.3 (Server Favorites & Notifications):** Created `ServerFavoritesParser.ets` & `NotificationsParser.ets`, upgraded `FavoritesView` to 3 tabs (**未名收藏 / 本地帖子 / 本地版面** with unread orange dot, latest-post tap, and 1-tap **导入到本地**), created `NotificationsPage.ets`, and added Notifications icon + unread badge in `TopTenView` & `SettingsView`. Verified live on Emulator: `ServerFavorites parsed: count=6 unread=6`, `Notifications parsed: filter=all items=0 unread=0 page=1/1`.
- **M2.0b GET-Only Spike (31 APIs, 33 Clues):** Scanned 7 HTML pages (`/home`, `/favorites`, `/boards/CampusInfo`, `/topics/<num>`, `/notifications`, `/boards/CampusInfo/new`, `/posts/<num>/reply`) + 18 prioritized `/_nuxt/*.js` chunks. Confirmed:
  - CSRF header: **`x-csrf-token`** (from `__NUXT_DATA__.csrf`); `401` on expired API requests.
  - Endpoints: `/api/boards/<slug>/topics`, `/api/topics/<topicId>/replies`, `POST /api/boards/<slug>/favorite` (`{ action: "add" | "remove" }`), `/api/my/favorites{/order,/read}`, `POST /api/attachments` (`FormData`: `target`, `uploadKey`, `file`, max `20 MB` / `4096 px`), `/api/content/preview`, `/api/reports{/categories}`, `/api/users/suggestions`.
- **Verification & Deployment:**
  - `verify_mvp_release.js`: **PASS** (`116` files, `0` secrets, `57` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `202` matching string keys).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 16 s 17 ms`**.
  - **Phone (`5MT0226127005615`):** Signed HAP installed cleanly (launch skipped while screen is locked).
  - **Emulator (`127.0.0.1:5555`):** Unsigned HAP installed (login preserved); visually inspected Favorites, Board Search (`中文`), Settings Profile Card, and Notifications screenshots — zero GPU artifacts.

### Technical decisions
- Keep all writes gated behind exact body schema verification (`D9V0vtgD.js`, `Bio7zReh.js`) and explicit user preview/confirm with **0 auto-retries on POST**.
- Never log nicknames, UIDs, institutions, CSRF token values, cookies, or private messages.

### Problems / blockers
- Physical phone screen was locked (`Error Code: 10106102`) during auto-launch after install; user can open the app directly once unlocked.

### Next steps
1. User verifies Bug 1, Bug 2, Profile Card, Server Favorites, and Notifications on their unlocked physical phone.
2. Run a tiny GET-only inspection of `D9V0vtgD.js` (`boards-slug-new`) and `Bio7zReh.js` (`posts-id-reply`) for exact POST JSON body fields, then implement **M2.2** (Compose Thread & Reply with RDB draft auto-save, `x-csrf-token`, server favorite toggle `POST /api/boards/<slug>/favorite`, preview/confirm, and 0 auto-retries on POST).

### Files changed
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `model/BbsModels.ets`, `Index.ets` — Added bootstrap/unread/profile keys & M2.1/M2.3 models.
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets` — Added `had_verified_session`.
- `commons/common_network/src/main/ets/inspect/M20ContractInspector.ets`, `client/BbsHttpClient.ets`, `Index.ets` — Upgraded M2.0b inspector, `VerifySessionOutcome`, `peekPrefetchedHomeHtml()`.
- `data/bbs_datasource/src/main/ets/parser/{UserProfileParser,ServerFavoritesParser,NotificationsParser,BoardDirectoryParser}.ets`, `repository/PkuBbsRepository.ets`, `Index.ets` — Added M2.1/M2.3 parsers & 24h all-zones board index.
- `entry/src/main/ets/entryability/EntryAbility.ets`, `services/AppServices.ets`, `model/NavRouteParams.ets`, `pages/Index.ets`, `views/{LoginWebViewView,BoardsView,SearchPage,TopTenView,FavoritesView,NotificationsPage,SettingsView,SpikeDiagnosticsView}.ets`, `resources/{base,zh_CN}/element/string.json` — Fixed Bug 1/2 and shipped M2.1 + M2.3 (`202` keys).
- `docs/spikes/03-write-and-notifications-spike.md`, `DEVLOG.md` — Recorded M2.0b verified APIs & progress.

### Open questions
- Exact POST JSON body field names inside `D9V0vtgD.js` & `Bio7zReh.js`, and which test board (if any) to use for live M2.2 write verification.

---

## 2026-12-26 — Phase 2 M2.0 Read-Only Contract Discovery Spike (`docs/spikes/03-write-and-notifications-spike.md`)

### Date
2026-12-26

### Goal
- Execute the strictly GET-only **M2.0** spike on the authenticated `Mate 90 Pro` Emulator (`127.0.0.1:5555`) to map verified contracts for Account Profile, Server Favorites, Notifications/Unread Badge, CSRF token source, and Compose/Reply editors before writing any Phase 2 (P1) UI or POST code.

### Completed
- Created `commons/common_network/src/main/ets/inspect/M20ContractInspector.ets` (zero PII, zero CSRF/cookie values, strictly redacted schemas & tag-only skeletons) and exported it from `common_network`.
- Added `getStaticScript()` (restricted strictly to `/_nuxt/` on `bbs.pku.edu.cn`) and strictly GET-only `runM20ReadOnlySpike()` to `BbsHttpClient.ets`.
- Wired button **6. 运行 M2.0 只读契约探测 (发帖/收藏/通知)** in `SpikeDiagnosticsView.ets` (`171` matching `$r('app.string.*')` keys in `base`/`zh_CN`).
- Verified offline audit (`verify_mvp_release.js`: **PASS**, `111` files, `0` secrets, `53` `.ets` files, `0` GPU triggers, `0` hardcoded Chinese) and built (`hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 10 s 314 ms`**).
- Hot-installed `entry-default-unsigned.hap` on `Mate 90 Pro` Emulator (`127.0.0.1:5555`, preserving authenticated PKU IAAA session) and triggered **6. 运行 M2.0 只读契约探测** via `uitest`.
- **Verified Live Contracts (`[M20]` `hilog`):**
  - **Routes:** `/profile`, `/profile/accounts`, `/users/<num>`, `/preferences`, `/favorites`, `/highlights/favorites`, `/notifications` (`?filter=<val>`), `/boards/<BoardSlug>/new`, `/posts/<num>/reply`.
  - **CSRF source:** Stored inside `__NUXT_DATA__` (`csrf` key near `uid`, `verified`, `stage`, `institution`), **not** `<meta>` tags.
  - **Server Favorites (`/favorites`):** `div#favorites-list` → `div.favorite-block` (`a.block-link`, `a.red.dot`, `span.name`, `a.update`) + Nuxt keys (`slug`, `name`, `today`, `readOnly`, `lastPost`, `unread`).
  - **Notifications (`/notifications`):** `span#icon-mail` → `span.notice-digit`, `div.mail-head` → `div.mail-list` → `div.list-filter` + Nuxt keys (`items`, `paging`, `unread`).
  - **Post/Board Capability Flags:** `canReply`, `canEdit`, `canDelete`, `canReact`, `canReport`, `canFollow`, `readOnly`, `locked`, `noReply`, `sanctioned`.
- Documented full findings in `docs/spikes/03-write-and-notifications-spike.md`.

### Technical decisions
- **Ship read-only P1 first:** `/favorites`, `/notifications`, and `/profile` summary are 100% verified and safe to implement immediately; native POST submission (**M2.2**) stays gated on a targeted M2.0b JS chunk scan (never invent POST URLs/CSRF headers).
- **Keep Emulator on `unsigned` HAP** so the authenticated PKU IAAA session stays intact while the physical phone is disconnected.

### Problems / blockers
- First 6 alphabetically-sorted `/_nuxt/*.js` chunks contained no API strings (`JS_API: (none)`, `JS_WRITE: (none)`); follow-up M2.0b should scan the real entry + editor chunks and `/boards/<slug>/new`, `/posts/<num>/reply`.

### Next steps
1. Implement **M2.1** (read-only account profile card + in-context re-auth hardening) and **M2.3** (server Favorites `/favorites` sync + `/notifications` reader & unread badge).
2. Run targeted **M2.0b** GET-only JS chunk scan to lock exact POST/CSRF contracts before building **M2.2** Composer & Reply UI.

### Files changed
- `commons/common_network/src/main/ets/inspect/M20ContractInspector.ets`, `Index.ets`, `client/BbsHttpClient.ets` — Added strictly GET-only M2.0 inspector & runner.
- `entry/src/main/ets/views/SpikeDiagnosticsView.ets`, `resources/{base,zh_CN}/element/string.json` — Added ActionRow #6 (`171` string keys).
- `docs/spikes/03-write-and-notifications-spike.md` — Created Phase 2 M2.0 spike report.
- `DEVLOG.md` — Logged M2.0 completion.

### Open questions
- Exact POST endpoints, JSON body fields, and CSRF header name for new thread / reply / reactions / favorite toggle (queued for M2.0b).

---

## 2026-12-26 — Real-Device QA Pass (`SGT-AL10`, HarmonyOS 7.0.0.130) & 4 Post-QA Fixes

### Date
2026-12-26

### Goal
- Verify `v1.0.0-mvp` on a physical HarmonyOS smartphone (`SGT-AL10`, `7.0.0.130(SP6C00E130R3P3)`) and fix the 4 real-device findings before starting Phase 2 (P1).

### Completed
- **Real-Device QA (All 8 Checklist Items Passed):**
  - Confirmed clean startup, PKU IAAA persistence, single startup `/home` prefetch, real Wi-Fi/5G latency (**`178 ms`** for `90 KB` gzip thread HTML, **`12 ms`** parse, **`63–317 ms`** avatars), reactive **按时间 / 楼层树** pill highlight, Search & Web fallback, offline Favorites, themes/font scales/image policies, zero Vulkan GPU tearing, and clean logout.
- **4 Post-QA Fixes Shipped & Verified on `SGT-AL10`:**
  1. **Phantom last-floor icon (`iconfont-fatie.png`):** Added `trimPostCardTail()` and split `isUsableAvatarUrl()` / `isUsableContentImageUrl()` in `ThreadDetailParser.ets`; bumped thread cache key to `thread:v3:`.
  2. **Board search bar jumping above IME:** Pinned `BoardsView` header, `TextInput`, and horizontal zone pills (`.align(Alignment.Start)`) above the vertical `Scroll()`.
  3. **Unread thread / short `Scroll` vertical centering:** Added `.align(Alignment.Top)` to all vertical `Scroll()` containers across `entry/src/main/ets/`.
  4. **Chinese board display names in zone tabs (e.g., `学部院系`):** Updated `BoardDirectoryParser.ets` with `pickBetterBoardName()`, `parseSsrDirectory()` single-board card handling, `items` fallback, and redacted `[DATA] Boards meta:` logging; bumped board cache key to `boards:v2:` and hid duplicate `slug` subtitle in `BoardsView.ets`.
- **Housekeeping:** Added `.sign/` to `.gitignore` and unstaged `.sign/sign-config.json5` (preserved locally).

### Technical decisions
- Keep local `signingConfigs` and `.sign/` strictly outside Git history.
- Keep `entry-default-unsigned.hap` for Emulator updates so the Emulator PKU IAAA session stays intact while the physical phone is away.

### Problems / blockers
- Phone USB connection disconnected while user is away; continuing Phase 2 M2.0 spike on `Mate 90 Pro` Emulator (`127.0.0.1:5555`).

### Next steps
- Run strictly GET-only **M2.0** contract discovery spike (`M20ContractInspector`) on Emulator and document findings in `docs/spikes/03-write-and-notifications-spike.md`.

### Files changed
- `.gitignore` — Added `.sign/`.
- `data/bbs_datasource/src/main/ets/parser/ThreadDetailParser.ets`, `BoardDirectoryParser.ets`, `repository/PkuBbsRepository.ets` — Post-QA parser & cache-key fixes (`thread:v3:`, `boards:v2:`).
- `entry/src/main/ets/views/{BoardsView,ThreadDetailPage,SearchPage,BoardThreadsPage,TopTenView,FavoritesView,SettingsView,DisclaimerView}.ets`, `pages/Index.ets` — Top-aligned vertical `Scroll` containers & pinned board search header.
- `DEVLOG.md` — Recorded real-device QA pass and fixes.

### Open questions
- Exact write/reply, CSRF, server favorites, and mail/notification contracts (resolved in M2.0 spike next).

---

## 2026-12-26 — Option A: Lock Phase 1 Read-Only MVP (`v1.0.0-mvp`) & Real-Device QA Runbook

### Date
2026-12-26

### Goal
- Lock the completed Phase 1 Read-Only MVP as **`v1.0.0-mvp`**, bump `AppScope/app.json5` to `1.0.0`, update `README.md` / `ROADMAP.md`, create `docs/REAL_DEVICE_QA.md` for physical HarmonyOS phone testing, run a full pre-commit security/privacy audit, and create the clean initial Git commit + annotated tag `v1.0.0-mvp`.

### Completed
- Bumped `AppScope/app.json5` `versionName` to `1.0.0`.
- Updated `README.md` with full `v1.0.0-mvp` feature summary, module map, and Emulator + Physical Phone instructions.
- Created `docs/REAL_DEVICE_QA.md` covering USB debugging, DevEco Studio `26.0.1` automatic signing, real-network `[HTTP]`/`[IMG]` timing comparison, Vulkan GPU `BlurStyle` evaluation, and full QA checklist.
- Checked off completed Phase 0 & Phase 1 Exit Criteria in `ROADMAP.md`.
- Verified clean repository hygiene (no build outputs, signing keys, or raw cookies tracked) before committing and tagging `v1.0.0-mvp`.

### Technical decisions
- **Local commit + annotated tag only (no remote push):** Leaves remote publishing fully under user control.
- **Keep solid native surfaces in `v1.0.0-mvp`:** Works artifact-free on both non-Vulkan Emulators and physical phones; subtle frosted `BlurStyle` / `HdsNavigation` scroll blur can be evaluated cleanly after physical Vulkan phone QA.

### Problems / blockers
- None.

### Next steps
1. Follow `docs/REAL_DEVICE_QA.md` to sign and install `v1.0.0-mvp` on a physical HarmonyOS 6.0+ phone and log real-world `[HTTP]`/`[IMG]` timings.
2. Decide next feature milestone: Phase 2 (`M2.0` write/reply & notifications spike) or Phase 3 (`M3.1` EN/KO/JA + translation, `M3.3` Pad/2-in-1/PC adaptation, `M3.4` Service Cards).

### Files changed
- `AppScope/app.json5` — Bumped `versionName` to `1.0.0`.
- `README.md` — Updated for `v1.0.0-mvp`.
- `ROADMAP.md` — Checked off Phase 0 & Phase 1 Exit Criteria.
- `docs/REAL_DEVICE_QA.md` — Created physical HarmonyOS phone signing & QA runbook.
- `DEVLOG.md` — Logged `v1.0.0-mvp` release lock.

### Open questions
- Real-device Wi-Fi/5G latency & Vulkan `BlurStyle` rendering behavior once tested on phone.

---

## 2026-12-26 — M1.5.3 Fix Reactive Segmented Pill Highlight (`ThreadDetailPage`)

### Date
2026-12-26

### Goal
- Fix the **按时间 / 楼层树** segmented pill highlight staying out of sync with the selected mode.

### Completed
- **Root Cause:** `@Builder private FilterPill(label, active: boolean, onTap)` captured `active` by value instead of reading component state directly inside the builder.
- **Fix:** Switched `layoutMode` to `@StorageLink(APP_STORAGE_THREAD_LAYOUT)` and replaced `FilterPill` with direct reactive `@Builder`s (`OpFilterPill` and `LayoutPill`) in `entry/src/main/ets/views/ThreadDetailPage.ets` (matching `SettingsView`'s `ThemePill`/`FontPill`).
- **Live Confirmation:** User confirmed both **profile avatars** and **thread photos** now load cleanly on Top #1 (`/topics/6335098693726`).

### Technical decisions
- Keep segmented pill `@Builder`s reading `@State`/`@StorageLink` properties directly so ArkUI tracks highlight updates automatically during `animateTo`.

### Problems / blockers
- None — awaiting user choice of next phase (Real Phone Test / Phase 2 Write Features / Phase 3 Multilingual, Multi-Device & Service Cards).

### Next steps
- User chooses next priority from `ROADMAP.md` (Option A: Lock MVP & test on real HarmonyOS phone; Option B: Phase 2 P1 posting/replying, server favorites sync & notifications; Option C: Phase 3 EN/KO/JA + translation, Pad/2-in-1/PC adaptation & Service Cards).

### Files changed
- `entry/src/main/ets/views/ThreadDetailPage.ets` — Switched `layoutMode` to `@StorageLink` and replaced `FilterPill` with reactive `OpFilterPill` & `LayoutPill`.
- `DEVLOG.md` — Logged M1.5.3 fix.

### Open questions
- Which next milestone to prioritize (Option A, B, or C)?

---

## 2026-12-26 — M1.5.2 Image Session Isolation, 45s Timeout, Downsampling & Tree Layout Polish

### Date
2026-12-26

### Goal
- Fix image download timeouts (`Error: Timeout was reached` at 15 s) and navigation starvation observed on `/topics/6335098693726` (`/media/uploads/2722893–2722895`).
- Add instant animated feedback + nested count hint when toggling **按时间 / 楼层树**.
- Remove redundant **"回复 XX 楼"** callouts in **楼层树** mode (keeping them in **按时间** mode only).

### Completed
- **Root Causes Found in `hilog`:**
  - Every photo on `/topics/6335098693726` hit the **15 s** `transferMs` limit (`14:53:57 → 14:54:12`, `14:54:02 → 14:54:17`, `14:54:03 → 14:54:18`).
  - Because images shared `ConcurrencyGate(3)` and `session` with HTML fetches, 3 slow uploads starved `GET /boards/PieBridge` until it timed out too (`14:54:12 → 14:54:27`).
- **Fixes Shipped:**
  1. **Dedicated Image RCP Session (`BbsHttpClient`):** Split `imageSession` (`imageGate(2)`, `imageBucket(6,4)`, `Accept: image/avif,image/webp,image/*`, `connectMs: 15000`, `transferMs: 45000`, `maxBytes: 15 MB`, `24 MB` L1 cache) away from HTML `session` so photos can never block navigation. Added `[IMG]` timing/byte telemetry and `cancelPendingImages()`. Updated `UnauthenticatedHttpClient` timeout to `45 s` and `Accept: image/*`.
  2. **Smart Downsampling & Cancel on Exit:** `AuthenticatedImageView` now reads `source.getImageInfo()` and downsamples photos larger than `1600 px` via `desiredSize`; `ThreadDetailPageView.aboutToDisappear()` calls `cancelPendingImages()` so leaving a photo thread immediately frees bandwidth.
  3. **Smooth Layout Toggle Feedback & Cleaner Tree Mode (`ThreadDetailPageView`):** Wrapped `setLayoutMode()` in `animateTo(220 ms, Curve.EaseOut)`, added a live single-line status hint (`当前按发布时间排序` vs `已切换为楼层树 · N 条嵌套回复已归组`), and restricted the `"回复 N楼 · Author"` badge to **按时间 (Flat)** mode only so **楼层树 (Tree)** stays clean and uncluttered.
- **Verification:**
  - Offline audit (`verify_m15_polish.js`): **PASS** (`52` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `169` matching string keys).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 9 s`** (0 errors; fixed 1 duplicate `close()` match in `UnauthenticatedHttpClient`).
  - Hot-installed (`hdc install -r`, login preserved), relaunched on `Mate 90 Pro`, cold-start `/home` seeded in `1.96 s` (`topTen=10 hotBoards=10`), and visually verified screenshot clean (`1280×2832`).

### Technical decisions
- **Isolate HTML vs. media queues:** Prevents large uploads from ever stalling page navigation or search.
- **Downsample inline photos to max edge `1600 px`:** Protects memory on multi-photo threads without visibly degrading phone-screen sharpness.

### Problems / blockers
- None — ready for live re-test of Top #1 (`/topics/6335098693726`).

### Next steps
1. User reopens `/topics/6335098693726`, verifies photos load cleanly (and navigation stays fast even while photos download), and verifies smooth **按时间 / 楼层树** switch + clean Tree cards.
2. Check `[IMG]` telemetry in `hilog` for exact photo file sizes and speeds.

### Files changed
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Dedicated `imageSession`/`imageGate`, `45 s` timeout, `15 MB` cap, `24 MB` cache, `cancelPendingImages()`, `[IMG]` telemetry.
- `entry/src/main/ets/views/AuthenticatedImageView.ets` — Max-`1600 px` downsampling and quiet cancellation on dispose.
- `entry/src/main/ets/views/ThreadDetailPage.ets` — `cancelPendingImages()` on exit, `animateTo` toggle, nested count status hint, and Flat-only reply badge.
- `entry/src/main/resources/{base,zh_CN}/element/string.json` — Added 4 layout hint strings (`169` total).
- `DEVLOG.md` — Logged M1.5.2 milestone.

### Open questions
- Exact file sizes & download duration of `/media/uploads/2722893–2722895` (logged via `[IMG]` on next open).

---

## 2026-12-26 — M1.5.1 Bugfix: Authors, Avatars, Thread Images, WebView Subresources & Flat/Tree Reply Layout

### Date
2026-12-26

### Goal
- Fix missing author usernames (`未提供`) and add circular user profile avatars in `ThreadDetailPage`.
- Fix missing thread images in both native `ThreadDetailPage` and `WebFallbackPage` (keeping cookie isolation for external image hosts).
- Add user-selectable **Flat (`按时间`) / Tree (`楼层树`)** reply layout with `parentPostId` connections.

### Completed
- **Root Causes Diagnosed:**
  - Every author displayed `未提供` because `ThreadDetailParser` only checked `post.get('author')` in `__NUXT_DATA__`, missing other Nuxt keys (`user`/`owner`) and ignoring SSR `<p class="username">` + `<img class="portrait">` inside `<div class="post-card">`.
  - Images failed in the native reader because `ThreadDetailParser` only matched `<img src="/media/attachments/...">` and only read `url`/`path` on attachment objects; images failed in `WebFallbackPage` because `onLoadIntercept` blocked all non-`bbs.pku.edu.cn` requests including `!event.data.isMainFrame()` subresources.
- **Fixes & New Features Shipped:**
  1. **Dual-layer `ThreadDetailParser` upgrade:** Merges Nuxt (`user`/`owner`/`author`/`poster`/`creator`) with SSR `post-card` (`username`, `img.portrait`, body + attachment images); expands attachment URL keys (`url`/`path`/`src`/`fileUrl`/`downloadUrl`/`thumbUrl`); extracts `parentPostId`/`rootPostId`; emits redacted `[DATA] Thread meta:` diagnostics (`floors`, `authors`, `avatars`, `parents`, `imgs`, `atts`, `postKeys`, `imgHints` — zero PII).
  2. **Bumped thread cache key (`thread:v2:`):** Guarantees stale pre-fix cached threads refresh cleanly with authors, avatars, images, and `parentPostId`.
  3. **Cookie-isolated external image loading:** Added bounded L1 byte LRU (`8 MB` / `30` entries) + `getBytes()` on `UnauthenticatedHttpClient` (strictly HTTPS, zero cookies); updated `AuthenticatedImageView` and added `AvatarImageView` (`30vp` circle + `person_fill` fallback) to route `bbs.pku.edu.cn` via `BbsHttpClient` and external HTTPS via `UnauthenticatedHttpClient`.
  4. **`WebFallbackPage` subresource fix:** `onLoadIntercept` now blocks non-`bbs.pku.edu.cn` hosts only when `isMainFrame()` is `true`, allowing HTTPS subresources (while logging masked `[WEB-SUB]` hosts and still blocking cleartext/external navigation).
  5. **User-selectable Flat / Tree reply layout (`ThreadTreeBuilder`):** Added `ThreadLayoutMode` (`FLAT`/`TREE`) persisted in `AppPreferencesStore`. Tree mode groups replies recursively beneath their direct parent floor (cycle-safe, max depth `3`) with crisp left indent + brand accent bar; Flat mode keeps chronological order with **"回复 N楼 · Author"** callout badges & parent snippet!
- **Verification:**
  - Offline audit & unit tests (`verify_m15_fixes.js`): **PASS** (`52` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `165` matching string keys, `ThreadTreeBuilder` flat/tree/cycle tests passed).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 10 s 660 ms`** (0 errors).
  - Hot-installed (`hdc install -r`, auth & favorites preserved), relaunched on `Mate 90 Pro`, and visually verified clean (`1280×2832`).

### Technical decisions
- **Strict cookie isolation for images:** External HTTPS images/avatars never pass through `BbsHttpClient` — PKU BBS cookies remain strictly attached to `https://bbs.pku.edu.cn` only.
- **Outer `Row` + spacer for Tree indentation:** Avoids `width('100%') + margin.left` right-edge clipping inside `Scroll`.

### Problems / blockers
- None — ready for live verification on `/topics/6335098693726` (checking `[DATA] Thread meta:` and `[WEB-SUB]` logs if any special photo markup remains).

### Next steps
1. User opens `/topics/6335098693726` (Top #1 thread), checks authors, avatars, images, **按时间 / 楼层树** toggle, and **网页视图**, then replies `Done, read hilog`.
2. Verify `[DATA] Thread meta:` / `[WEB-SUB]` in `hilog` and refine any remaining site-specific photo markup if needed.

### Files changed
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `layout/Breakpoint.ets`, `Index.ets` — Added `avatarUrl`, `parentPostId`, `rootPostId`, `ThreadLayoutMode`, `APP_STORAGE_THREAD_LAYOUT`.
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets` — Added `getThreadLayoutMode()` / `setThreadLayoutMode()`.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Added cookie-free `UnauthenticatedHttpClient.getBytes()` + LRU.
- `data/bbs_datasource/src/main/ets/parser/ThreadDetailParser.ets`, `ThreadTreeBuilder.ets`, `repository/PkuBbsRepository.ets`, `Index.ets` — Upgraded parser, added tree builder, bumped cache key to `thread:v2:`.
- `entry/src/main/ets/entryability/EntryAbility.ets`, `views/AuthenticatedImageView.ets`, `views/AvatarImageView.ets`, `views/ThreadDetailPage.ets`, `views/WebFallbackPage.ets`, `resources/{base,zh_CN}/element/string.json` — Added avatars, Flat/Tree toggle, cookie-free external image support, and WebView subresource fix (`165` keys).
- `DEVLOG.md` — Logged M1.5.1 bugfix & reply-threading milestone.

### Open questions
- Exact image host/path prefix used by photos inside `/topics/6335098693726` (captured automatically in `[DATA] Thread meta:` / `[WEB-SUB]`).

---

## 2026-12-26 — M1.5 Search, Image Load Policy, Open-in-Browser Fallback & Phase 1 MVP Sign-Off (`1.0.0-mvp`)

### Date
2026-12-26

### Goal
- Complete the remaining Phase 1 Read-Only MVP requirements (`FR-06`, `FR-07`, `FR-09`): Search, Image Auto-Load Policy, Open Original Web Page fallback, and HTTP compression/latency telemetry.
- Reconcile `PRD.md` Section 6 verification statuses for Phase 1 MVP sign-off.

### Completed
- **Unread Thread Latency Findings (`hilog`):**
  - Pure-ArkTS parsing takes `3–18 ms`.
  - Warm HTTP responses from `bbs.pku.edu.cn` return in `0.82–1.22 s`; cold idle reconnects take `2.25–2.35 s` through the Windows Emulator virtual NAT.
  - Added non-PII `[HTTP] GET <url> status=... ms=... bytes=... enc=...` telemetry in `BbsHttpClient.getHtml()` to report transfer compression (`gzip`/`br`) and timing on future network requests.
- **Image Auto-Load Policy (`FR-09`):**
  - Added `ImageLoadPolicy` (`ALWAYS` / `WIFI_ONLY` / `MANUAL`) + `APP_STORAGE_IMAGE_POLICY` in `common_core`, persisted in `AppPreferencesStore` and initialized in `EntryAbility`.
  - Added **图片加载策略** segmented pill card in `SettingsView` and respected policy inside `AuthenticatedImageView` (checking `connection.NetBearType.BEARER_WIFI` for Wi-Fi-only and showing a clean tap-to-load pill for manual/non-Wi-Fi).
- **Scoped Open-in-Browser Fallback (`FR-06`):**
  - Created `WebFallbackPage` (hardened ArkWeb restricted strictly to `HostAllowlist.isBbsCookieHost`, `MixedMode.None`, no file/geo access), accessible from `ThreadDetailPage`'s top bar (`sys.symbol.link`) and error banner.
- **Search (`FR-07`):**
  - Added `ReadCacheStore.listByKind(kind, limit)` for instant offline search over cached threads.
  - Created `SearchPage` (entry button in `TopTenView` header) with 3 native segments:
    1. **搜版面** — Instant search across board directory by name, slug, or zone.
    2. **已读与收藏** — Instant offline search across local RDB favorites + cached read thread titles/authors/body text.
    3. **站内网页搜索** — Authenticated ArkWeb scoped strictly to `bbs.pku.edu.cn`, intercepting `/topics/<num>`, `/posts/<num>`, and `/boards/<slug>` clicks natively and logging masked `[M02-SEARCH]` route templates (zero query values/PII).
- **Verification & MVP Sign-Off:**
  - Offline audit (`verify_m15_mvp.js`): **PASS** (`50` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `161` matching `base`/`zh_CN` string keys, all M1.5 markers present).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 8 s 338 ms`** (0 errors; fixed 1 duplicate `edit_file` match on `BoardsView` in `Index.ets`).
  - Hot-installed (`hdc install -r`, auth & favorites preserved), relaunched on `Mate 90 Pro`, and verified `hilog`:
    - `FavoritesStore initialized`, `ReadCacheStore initialized`, `[AUTH] Verify /home: HTTP 200 ... authed=true`, `[DATA] Home seeded from startup verify: topTen=10 hotBoards=10`.
  - Live screenshot (`1280×2832`) visually verified clean with new Search button in **十大热门** header and zero GPU artifacts.
  - Updated `PRD.md` Section 6 (`FR-01`–`FR-10` marked implemented/verified for Phase 1 MVP).

### Technical decisions
- **Zero fabricated search API:** Used a 3-tier honest Search experience (instant boards + offline cached/favorites + scoped WebView search bridge with masked `[M02-SEARCH]` logging) until the remote search route/format is explicitly verified.
- **Keep `1.0.0-mvp` strictly read-only:** Posting, replying, editing, deleting, server favorites sync, and notifications remain scoped to Phase 2 (P1).

### Problems / blockers
- None — **Phase 1 Read-Only MVP is complete and ready for user QA / physical device testing.**

### Next steps
1. Test **Search**, **图片加载策略**, and **在网页中打开原帖** on `Mate 90 Pro` Emulator (and capture `[M02-SEARCH]` + `[HTTP]` compression logs if using Web Search or opening unread threads).
2. Test on a physical HarmonyOS 6.0+ phone (requires DevEco Studio signing config) to validate real-world network latency and optional subtle `BlurStyle` glass effects.
3. Plan Phase 2 (P1: posting/replying, auth hardening, server favorites sync, notifications) or Phase 3 (EN/KO/JA + translation, Pad/2-in-1/PC split layout, Service Cards).

### Files changed
- `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `commons/common_core/Index.ets` — Added `ImageLoadPolicy` & `APP_STORAGE_IMAGE_POLICY`.
- `commons/common_storage/src/main/ets/preferences/AppPreferencesStore.ets`, `commons/common_storage/src/main/ets/rdb/ReadCacheStore.ets` — Added image policy persistence & `listByKind()`.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Added `[HTTP]` latency & `content-encoding` telemetry.
- `entry/src/main/ets/entryability/EntryAbility.ets`, `model/NavRouteParams.ets`, `pages/Index.ets` — Bootstrapped image policy & wired `Search` / `WebFallback` routes.
- `entry/src/main/ets/views/AuthenticatedImageView.ets`, `SettingsView.ets`, `ThreadDetailPage.ets`, `TopTenView.ets`, `SearchPage.ets`, `WebFallbackPage.ets` — Shipped Image Load Policy, Open-in-Browser fallback, and 3-tab Search.
- `entry/src/main/resources/{base,zh_CN}/element/string.json` — Added 17 new strings (`161` total) and updated version label to `1.0.0-mvp`.
- `PRD.md`, `DEVLOG.md` — Updated Section 6 verification statuses and logged Phase 1 MVP sign-off.

### Open questions
- Remote search endpoint/format on `bbs.pku.edu.cn` (captured automatically as masked `[M02-SEARCH]` when user tests Web Search).

---

## 2026-12-26 — Performance Optimization: L1/L2 Read Cache, SWR, Image Byte LRU & Startup Dedup

### Date
2026-12-26

### Goal
- Diagnose the ~1.4–2.9 s load time observed in M1.4 `hilog` and eliminate redundant network waits when revisiting previously read threads, boards, and zones or cold-starting the app.

### Completed
- **Root-Cause Diagnosis (`hilog`):**
  - Pure-ArkTS Nuxt/SSR parsing took only **3–15 ms** per page.
  - Virtually all delay came from zero caching (e.g., reopening `/topics/6335098693707` waited `2.78 s`, reopening `/boards/CanteenDorm` waited `2.91 s`), a duplicate cold-start `GET /home` (`3.8 s` auth verify + `1.4 s` Top Ten reload), and no image byte cache.
- **5 Optimizations Shipped:**
  1. **Persistent L2 Read Cache (`ReadCacheStore`):** Bounded `@kit.ArkData` `relationalStore` (`pkubbs_read_cache.db`, cap `120` rows with oldest-`accessed_at` LRU eviction) storing only parsed non-sensitive read-only JSON (never cookies, tokens, or raw HTML).
  2. **L1 In-Memory LRU + In-Flight Deduplication (`LruCache<T>`, `PkuBbsRepository`):** Bounded L1 caches (`home:2`, `boards:15`, `board_threads:30`, `thread_detail:40`) with TTLs (`2 min` home, `15 min` boards, `60 s` board threads, `3 min` thread detail) and in-flight request deduplication.
  3. **Instant Cache-First + Stale-While-Revalidate (SWR) UI:** `ThreadDetailPageView`, `BoardThreadsPage`, `BoardsView`, and `TopTenView` render cached L1/L2 data immediately (`< 20 ms`); skip network when fresh; silently revalidate in background when stale.
  4. **Startup `/home` Prefetch Hand-off (`BbsHttpClient`):** `verifyAuthenticatedHome()` saves the verified `/home` HTML into a single-use buffer consumed by `PkuBbsRepository.getHomeFeed()`, eliminating the duplicate cold-start request. Also added `connectionConfiguration: { maxConnectionsPerHost: 6, maxTotalConnections: 12 }`.
  5. **Image Byte LRU + Cache Controls:** Added bounded L1 byte LRU (`12 MB` / `40` entries) + in-flight dedup in `BbsHttpClient.getBytes()`. Added **缓存与存储** card in `SettingsView` (count + 1-tap clear preserving login & favorites) and auto-cleared caches on logout.
- **Verification:**
  - Offline audit & unit tests (`verify_perf_cache.js`): **PASS** (`48` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `144` string keys matched, LRU eviction/recency & cache markers passed).
  - `ohpm install --all`: `0s 66ms`; `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 8 s 808 ms`** (0 errors).
  - Hot-installed (`hdc install -r`, login preserved), relaunched on `Mate 90 Pro`, and verified `hilog`:
    - `ReadCacheStore initialized`
    - **Only ONE** `GET https://bbs.pku.edu.cn/home` on cold start (`2.79 s` total vs. `~5.2 s` before): `[DATA] Home seeded from startup verify: topTen=10 hotBoards=10`.
  - Live screenshot (`1280×2832`) visually verified clean with zero GPU artifacts.

### Technical decisions
- Keep read cache strictly isolated from auth cookies/tokens and auto-wipe it on sign-out while preserving user's local Favorites (`pkubbs_favorites.db`).
- Keep `Image` bytes in memory-only LRU (`12 MB` cap) for speed without bloating disk storage; persistent parsed text/JSON lives in `pkubbs_read_cache.db`.

### Problems / blockers
- None — ready for live testing and **M1.5 (Search + MVP Polish & Sign-Off)**.

### Next steps
1. User reopens a previously read thread/board on `Mate 90 Pro` to verify instant cache hits and tests **设置 → 缓存与存储**.
2. Proceed to **M1.5**: discover Search route (`div.search-box.bdwm-search-box`), build Search UI, polish accessibility/dark mode, and complete MVP sign-off.

### Files changed
- `commons/common_storage/src/main/ets/rdb/ReadCacheStore.ets`, `commons/common_storage/Index.ets` — Added persistent L2 read cache store.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Added RCP connection pool, startup `/home` prefetch hand-off, image byte LRU, in-flight dedup, and `clearCaches()`.
- `data/bbs_datasource/oh-package.json5`, `src/main/ets/cache/LruCache.ets`, `src/main/ets/repository/PkuBbsRepository.ets`, `Index.ets` — Added L1 LRU, L2 integration, SWR helpers, TTLs, and in-flight dedup.
- `entry/src/main/ets/services/AppServices.ets`, `entryability/EntryAbility.ets`, `views/ThreadDetailPage.ets`, `views/BoardThreadsPage.ets`, `views/TopTenView.ets`, `views/BoardsView.ets`, `views/SettingsView.ets`, `views/SpikeDiagnosticsView.ets` — Wired cache-first SWR UI, cache management card, and logout cleanup.
- `entry/src/main/resources/{base,zh_CN}/element/string.json` — Added 5 new cache/status strings (144 total).
- `DEVLOG.md` — Logged performance optimization milestone.

### Open questions
- None.

---

## 2026-12-26 — M1.4 Thread Detail, Replies, Quote Blocks, Image Viewer, RDB Favorites & Zone Filter Fix

### Date
2026-12-26

### Goal
- Record verified M0.2c `/topics/<num>`, `/posts/<num>`, and `/media/attachments/<num>` contracts.
- Fix the `BoardsView` zone filter HTTP 404 bug (numeric `id` sent instead of section `slug`).
- Ship M1.4: real floor-by-floor Thread Detail & Replies, Quote Blocks, OP-Only filter, Cookie-authenticated inline Image Viewer + Lightbox, and local `@kit.ArkData` `relationalStore` Favorites.

### Completed
- **Verified M0.2c Contracts (updated `docs/spikes/01-iaaa-webview-cookie-spike.md`):**
  - `GET /topics/<num>` (`37KB–132KB`, `__NUXT_DATA__` `3KB–19.7KB`): `posts` array, `board`, `paging`.
  - `GET /posts/<num>` (`39.9KB`, `__NUXT_DATA__` `4.1KB`): singular `post` object + `a.view-full-post[href="/topics/<num>?post=<num>"]`.
  - `GET /media/attachments/<num>`: cookie-authenticated binary image/attachment endpoint.
- **Zone Filter 404 Fix:**
  - Updated `BoardDirectoryParser.parseNuxtZones()` to prefer `slug` / `engName` over numeric `id`, and cross-checked `ssrZone.name → ssrZone.sectionParam` from live `href="/boards?section=..."` links.
- **Data & Storage Foundations:**
  - Extended `common_core` (`PostAttachment`, `PostFloor`, `ThreadDetailPage`, `FavoriteBoardRecord`, `FavoriteThreadRecord`, `APP_STORAGE_FAVORITES_VERSION`).
  - Added `BbsHttpClient.getBytes(url, maxBytes)` strictly scoped to `https://bbs.pku.edu.cn` (5 MB guard).
  - Created `ThreadDetailParser` (Nuxt `posts` array + singular `post` + SSR `div.post-card` fallback + `htmlToReadableText` + quote extraction + `/media/attachments/` image deduplication).
  - Created `FavoritesStore` (`@kit.ArkData` `relationalStore`, `pkubbs_favorites.db`, `favorite_boards` & `favorite_threads`, `ResultSet.close()` in `finally`), initialized in `EntryAbility`.
- **M1.4 Native HarmonyOS UI (`entry`):**
  - `AuthenticatedImageView` (`@kit.ImageKit` `PixelMap`, proper `release()` on `aboutToDisappear`, tap for full-screen lightbox).
  - `ThreadDetailPageView` (floor cards, `主楼`/`楼主` badges, quote blocks, IP region/likes, **全部楼层 / 只看楼主** toggle, **查看完整主题** for `/posts/<num>`, pagination, favorite star toggle, full-screen lightbox overlay).
  - `BoardThreadsPage`: added board favorite star toggle.
  - `FavoritesView` (Tab 3): real local **收藏的帖子 / 收藏的版面** segmented view with live `@Watch` updates and delete buttons.
  - Expanded externalized strings (`base` and `zh_CN`) to **139** matching keys (`0` hardcoded Chinese).
- **Verification:**
  - Offline audit & unit tests (`verify_m14.js`): **PASS** (`46` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `139` string keys matched, `htmlToReadableText`, zone slug fix, single-post/image tests, and `FavoritesStore` cleanup passed).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 9 s 765 ms`** (0 errors).
  - Hot-installed (`hdc install -r`, auth preserved), relaunched on `Mate 90 Pro`, and verified `hilog`:
    - `FavoritesStore initialized`
    - `[AUTH] Verify /home: HTTP 200 final=https://bbs.pku.edu.cn/home authed=true`
    - `[DATA] Home parsed: topTen=10 hotBoards=10`
  - Visual screenshot verification (`1280×2832`): crisp native HarmonyOS UI, zero GPU artifacts.

### Technical decisions
- **Owned PixelMap lifecycle:** `AuthenticatedImageView` owns and releases its own `PixelMap`; `ThreadDetailPageView` lightbox clears its reference on close without double-releasing the child thumbnail.
- **No `height('100%')` accent bar in quote rows:** Used `.border({ width: { left: 3 }, color: $r('sys.color.brand') })` for crisp, exact-height quote callouts inside `Scroll`.

### Problems / blockers
- None — ready for live user QA on zones, thread detail, images, and local favorites before M1.5 (Search + MVP Polish & Sign-Off).

### Next steps
1. User verifies **版面** zone pills, reading threads (including quotes & images), OP-only filter, **查看完整主题**, and starring boards/threads in **收藏**.
2. Implement **M1.5**: discover Search route (`div.search-box.bdwm-search-box`), add native Search UI, accessibility/dark-mode polish, and MVP sign-off.

### Files changed
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `commons/common_core/src/main/ets/layout/Breakpoint.ets`, `commons/common_core/Index.ets` — Extended thread/media/favorites models & storage key.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Added cookie-scoped `getBytes()`.
- `commons/common_storage/src/main/ets/rdb/FavoritesStore.ets`, `commons/common_storage/Index.ets` — Added ArkData RDB local favorites store.
- `data/bbs_datasource/src/main/ets/parser/BoardDirectoryParser.ets`, `HtmlEntityUtil.ets`, `ThreadDetailParser.ets`, `repository/PkuBbsRepository.ets`, `Index.ets` — Fixed zone filter 404 & added thread detail parser.
- `entry/src/main/ets/entryability/EntryAbility.ets`, `services/AppServices.ets`, `model/NavRouteParams.ets`, `pages/Index.ets`, `views/AuthenticatedImageView.ets`, `views/ThreadDetailPage.ets`, `views/BoardThreadsPage.ets`, `views/FavoritesView.ets` — Shipped M1.4 UI.
- `entry/src/main/resources/{base,zh_CN}/element/string.json` — Added 24 new externalized strings (139 total).
- `docs/spikes/01-iaaa-webview-cookie-spike.md`, `DEVLOG.md` — Updated verified M0.2c matrix and logged M1.4 milestone.

### Open questions
- Search endpoint/route format on `bbs.pku.edu.cn` (pending M1.5 verification).

---

## 2026-12-26 — M1.2 (`data/bbs_datasource`) & M1.3 Live Top Ten, Boards & Thread List UI

### Date
2026-12-26

### Goal
- Record verified M0.2b structural findings (`/home`, `/boards`, `/favorites`, `/boards/PKU_Suggest`, `/boards/PKU_Suggest/highlights`).
- Build the `data/bbs_datasource` HAR module with strict-ArkTS Nuxt 3 devalue + SSR HTML dual-layer parsers.
- Replace placeholder Top Ten & Boards tabs with live authenticated native HarmonyOS UI (`TopTenView`, `BoardsView`, `BoardThreadsPage`, and `ThreadPreviewPage` for M0.2c thread-detail discovery).

### Completed
- **Verified M0.2b Contracts (documented in `docs/spikes/01-iaaa-webview-cookie-spike.md`):**
  - `/home` (`49,992B`, `__NUXT_DATA__` `9,338B`): `section.topic-block.big-ten` (`span.rank-digit`, `a.topic-link`, `a.post-link`) + `topTen` / `hotBoards`.
  - `/boards` (`36,346B`, `__NUXT_DATA__` `5,386B`): `div#boards-list.boards-wrapper.zones` → `div.board-block` (`/boards?section=<val>`) + `sections` / `groups`.
  - `/boards/<BoardSlug>?page=<num>` (`77,313B`, `__NUXT_DATA__` `15,719B`): `div.board-rows` → `div.board-row[.pinned]` (`a.row-link` `/topics/<num>` or `/posts/<num>`, `div.row-title-text`, `div.row-author`) + `board` / `items` / `paging`.
  - `/boards/<BoardSlug>/highlights` & `/favorites` verified for later milestones.
- **M1.2 `data/bbs_datasource` HAR Module:**
  - Extended `common_core` (`BoardInfo`, `BoardZone`, `ThreadSummary`, `HomeFeedData`, `BoardDirectoryData`, `BoardThreadListPage`) and `common_network` (`BbsHttpClient.getHtml` with host allowlist, rate limiting, and `SESSION_EXPIRED` / `RATE_LIMITED` / `NOT_FOUND` / `UPSTREAM_SERVER` error mapping).
  - Created `data/bbs_datasource` HAR and linked via `ohpm install --all` (`0s 66ms`).
  - Implemented `HtmlEntityUtil`, `NuxtDevalueParser` (strict-ArkTS `Object.entries`, cycle guard, depth cap, tagged tuples, BFS lookup), `HomeFeedParser`, `BoardDirectoryParser`, `BoardThreadListParser`, and `PkuBbsRepository`.
  - Removed duplicate empty `"targetSdkVersion": ""` in root `build-profile.json5`.
- **M1.3 Live Native HarmonyOS UI (`entry`):**
  - `TopTenView`: Live ranked Top Ten card + clickable board chips + Hot Boards chip card + 3s refresh cooldown + session-expiry re-login banner.
  - `BoardsView`: Live Zone overview cards + horizontal zone filter pills + client-side instant board search filter.
  - `BoardThreadsPage` (`NavDestination`): Live paginated board thread list (`置顶` badge, attachment icon, reply count, load next page with dedupe guard).
  - `ThreadPreviewPage` (`NavDestination`): Displays selected thread metadata and runs one automatic redacted M0.2c `inspectStructure()` on tap to capture `/topics/<num>` or `/posts/<num>` markup for M1.4.
  - Moved Phase 0 Developer Diagnostics into **设置 → Phase 0 开发者诊断控制台** (`ROUTE_DIAGNOSTICS`).
  - Expanded externalized strings (`base` and `zh_CN`) from 78 to **115** matching keys (`0` hardcoded Chinese).
- **Verification:**
  - Offline audit & unit tests (`verify_m12_m13.js`): **PASS** (`40` `.ets` files, `0` GPU triggers, `0` password inputs, `0` hardcoded Chinese, `115` string keys matched, devalue cycle guard + SSR fixture tests passed).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 9 s 239 ms`** (0 errors, 0 `targetSdkVersion` warnings).
  - Hot-installed (`hdc install -r`, auth preserved), relaunched on `Mate 90 Pro`, and verified live `hilog`:
    - `[AUTH] Verify /home: HTTP 200 final=https://bbs.pku.edu.cn/home authed=true`
    - `[DATA] Home parsed: topTen=10 hotBoards=10`
  - Visual screenshot verification (`hdc shell snapshot_display`, `1280×2832`): **live Top Ten renders crisply with native HarmonyOS styling and zero GPU artifacts.**

### Technical decisions
- **Dual-layer parser (Nuxt devalue + SSR HTML merge):** Combines reliable SSR HTML anchors with rich Nuxt 3 `__NUXT_DATA__` fields (reply counts, pinned flags, pagination totals) without needing any Node/DOM third-party packages.
- **Keep `ThreadPreviewPage` honest:** Triggers one rate-limited redacted `[M02]` inspection on tap instead of guessing `/topics/<num>` or `/posts/<num>` floor/quote markup before verification.

### Problems / blockers
- None — waiting on one real thread tap on `Mate 90 Pro` so we can read redacted `[M02]` output for `/topics/<num>` or `/posts/<num>` and build M1.4 (Thread Detail, Replies, Quote Blocks, Image Viewer & Local RDB Favorites).

### Next steps
1. User browses **十大热门**, **版面**, and taps **one real thread** on `Mate 90 Pro`, then replies `"Done, read hilog"`.
2. Implement M1.4 (`ThreadDetailParser` + `ThreadDetailPage` + local `@kit.ArkData` `relationalStore` Favorites) and M1.5 (Search & Polish).

### Files changed
- `build-profile.json5`, `entry/oh-package.json5` — Registered `bbs_datasource` HAR and removed duplicate `targetSdkVersion`.
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `commons/common_core/Index.ets` — Extended shared BBS models.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets`, `commons/common_network/Index.ets` — Added `getHtml()` & `BbsHtmlResponse`.
- `data/bbs_datasource/*` — Created HAR module with Nuxt devalue + SSR parsers and `PkuBbsRepository`.
- `entry/src/main/ets/services/AppServices.ets`, `entry/src/main/ets/model/NavRouteParams.ets` — Wired repository & route params.
- `entry/src/main/ets/views/TopTenView.ets`, `BoardsView.ets`, `BoardThreadsPage.ets`, `ThreadPreviewPage.ets`, `SettingsView.ets`, `entry/src/main/ets/pages/Index.ets` — Shipped live M1.3 UI.
- `entry/src/main/resources/{base,zh_CN}/element/string.json` — Added 37 new externalized Chinese strings (115 total).
- `docs/spikes/01-iaaa-webview-cookie-spike.md`, `DEVLOG.md` — Recorded M0.2b verified contracts and M1.2/M1.3 milestone.

### Open questions
- Exact redacted markup & Nuxt payload structure for `/topics/<num>` and `/posts/<num>` (will capture automatically on first thread tap).

---

## 2026-12-26 — Authenticated `/home` M0.2 Findings, Emulator GPU Fix & M0.2b Inspector Upgrade

### Date
2026-12-26

### Goal
- Pull and document the authenticated `/home` Phase 0 M0.2 `hilog` output.
- Diagnose and eliminate the severe Emulator GPU triangle/scanline flashing seen on `Mate 90 Pro` (`hw.gpu.vulkan: "false"`).
- Upgrade `HtmlStructureInspector` (M0.2b) so `/boards/*` links and global nav/search chrome no longer crowd out non-board routes or Top Ten / Hot Boards skeletons.

### Completed
- **Authenticated `/home` M0.2 Findings (redacted `hilog`):**
  - Verified `HTTP 200 | https://bbs.pku.edu.cn/home | text/html;charset=utf-8 | bytes=49921 | loginRedirect=false | nuxt=true (9329B)`.
  - Verified script bundle `/_nuxt/zGgh0EIK.js`, navigation routes (`/home`, `/favorites`, `/boards`, `/boards/<BoardSlug>`), SSR landmarks (`section.topic-block.big-ten`, `section.topic-block.hot-boards`, `a.topic-link`, `a.post-link`, `div.search-box.bdwm-search-box`, `nav#left-nav`, `span#icon-mail`), and sample `__NUXT_DATA__` keys (`boardName`, `boardSlug`, `boards`, `hotBoards`, `data`, `link`, `name`, `nickname`, `csrf`, `onlineStatus`, `marks`, `capabilities`, `features`).
  - Updated `docs/spikes/01-iaaa-webview-cookie-spike.md` matrix with verified findings and remaining `[Needs M0.2b Verification]` targets.
- **Emulator GPU Rendering Fix (Native HarmonyOS Look Preserved):**
  - Diagnosed the blue diagonal triangle and purple vertical scanlines as Windows non-Vulkan Emulator (`hw.gpu.vulkan: "false"`) ANGLE/GLES compositor corruption triggered by `barBackgroundBlurStyle(BlurStyle.COMPONENT_THICK)`, `LoadingProgress()`, and `.clip(true)` + `.stateStyles()` on rounded cards inside `Scroll`.
  - Replaced `barBackgroundBlurStyle` on `Tabs` with solid `$r('sys.color.comp_background_list_card')` + `0.5vp` `$r('sys.color.comp_divider')` top border (`Index.ets`).
  - Removed `.clip(true)` and `.stateStyles()` on rounded grouped cards (`SpikeDiagnosticsView.ets`, `SettingsView.ets`) and added subtle vertical padding (`4vp`).
  - Replaced `LoadingProgress()` with clean `SymbolGlyph($r('sys.symbol.arrow_clockwise'))` (`SpikeDiagnosticsView.ets`, `LoginWebViewView.ets`).
  - Updated `docs/DESIGN_SYSTEM.md` with the non-Vulkan Emulator rendering compatibility guideline.
- **M0.2b Structure Inspector Upgrade:**
  - Added `nonBoardRouteTemplates` to `M02StructureReport` (`BbsModels.ets`) and logged `[M02] NON_BOARD_ROUTES` (`BbsHttpClient.ets`).
  - Raised limits (`MAX_SKELETONS=6`, `MAX_SKELETON_LEN=500`, `MAX_NUXT_KEYS=100`, `MAX_NON_BOARD_ROUTES=40`), prioritized content skeletons (`big-ten`, `hot-boards`, `topic-block`, `topic-link`, `post-link`) while skipping global chrome (`#detail-list`, `.search-box`, nav/menus), and prioritized diverse clickable sample chips (`/boards`, up to 5 non-`/boards/` links, up to 4 `/boards/<slug>` links preferring `CampusInfo` / `AcademicInfo`).
- **Verification:**
  - Offline audit (`verify_m02b_and_ui.js`): **PASS** (`28` `.ets` files, `0` forbidden GPU triggers, `0` password inputs, `0` hardcoded Chinese literals, `78` string keys matched, synthetic `/home` M0.2b fixture passed with zero raw PII leakage).
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL in 7 s 558 ms`** (0 errors).
  - Hot-installed (`hdc install -r`), relaunched on `Mate 90 Pro`, and confirmed persisted auth in `hilog`: `[AUTH] Verify /home: HTTP 200 final=https://bbs.pku.edu.cn/home authed=true` (`count=2 state=authenticated`).
  - Captured live `1280×2832` screenshot via `hdc shell snapshot_display` and inspected visually: crisp native HarmonyOS UI, blue triangle & purple scanlines completely resolved.

### Technical decisions
- Keep solid native card surfaces + `0.5vp` hairlines as the default baseline until physical Vulkan devices are tested in Phase 3; avoid `.clip(true)` + `.stateStyles` on rounded containers inside `Scroll`.
- Use `hdc shell snapshot_display` + `hdc file recv` for reliable real-time Emulator screenshots instead of `Emulator.exe -screenshot`.

### Problems / blockers
- Initial `M0.2a` output truncated `/home` non-board routes at `/boards/R*` and skeletons at `.search-box`. Waiting on one quick M0.2b tap run (`/home`, `/boards`, 1 `/boards/<slug>`, and 1 thread link) before locking parser contracts.

### Next steps
1. User taps **5. 运行 M0.2 结构探测 (/home)** and 2–3 discovered chips (`/boards`, 1 `/boards/<slug>`, 1 thread link), then replies `"Done, read hilog"`.
2. Implement real `data/bbs_datasource` HAR (`TaskPool` parser + offline fixtures + `AuthExpiryInterceptor`) and Phase 1 M1.3–M1.4 UI (Top Ten, Board Directory, Board Thread List, Thread Detail & Replies).

### Files changed
- `entry/src/main/ets/pages/Index.ets` — Solid native `Tabs` bar + `0.5vp` hairline divider.
- `entry/src/main/ets/views/SpikeDiagnosticsView.ets` — Removed `.clip(true)`, `.stateStyles()`, `LoadingProgress()`; surfaced `NonBoard` count & summary.
- `entry/src/main/ets/views/SettingsView.ets` — Removed `.clip(true)` on Account & Session card.
- `entry/src/main/ets/views/LoginWebViewView.ets` — Replaced `LoadingProgress()` with `SymbolGlyph`.
- `commons/common_core/src/main/ets/model/BbsModels.ets` — Added `nonBoardRouteTemplates`.
- `commons/common_network/src/main/ets/inspect/HtmlStructureInspector.ets` — Separated non-board routes, targeted content skeletons, raised Nuxt key limit, diversified sample paths.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Logged `[M02] NON_BOARD_ROUTES`.
- `docs/DESIGN_SYSTEM.md` — Recorded non-Vulkan Emulator rendering compatibility guidelines.
- `docs/spikes/01-iaaa-webview-cookie-spike.md` — Documented verified authenticated `/home` findings & updated M0.2 matrix.
- `DEVLOG.md` — Added this entry.

### Open questions
- Exact redacted markup & route templates for `section.topic-block.big-ten`, `/boards`, `/boards/<slug>`, and thread detail pages from the M0.2b tap run.

---

## 2026-12-26 — M0.2 Nuxt/Login Discoveries, Flash Fix & Native HarmonyOS Design System Upgrade

### Date
2026-12-26

### Goal
- Analyze redacted `hilog` output from the user's M0.2 Emulator run.
- Fix the guest-cookie session-detection bug and the diagnostics button flash/blink bug.
- Upgrade the UI to an authentic native HarmonyOS Design System (`sys.color.*`, `SymbolGlyph`, `20vp` rounded inset cards, capsule controls, translucent `BlurStyle.COMPONENT_THICK` bottom `Tabs`).

### Completed
- **M0.2 `hilog` Findings:**
  - Verified unauthenticated/expired signature: `GET https://bbs.pku.edu.cn/home` (zero cookies) → `HTTP 200`, `Final: https://bbs.pku.edu.cn/login`, `text/html`, `15,436` bytes.
  - Discovered `bbs.pku.edu.cn` is a **Nuxt** app (`/_nuxt/zGgh0EIK.js`), with `/login` exposing `/auth/iaaa` and `/recovery`.
  - Discovered **guest-cookie pitfall**: visiting `/login` itself issues `PHPSESSID` + `_Host-bbs_session` (`count=2`), so `cookieCount > 0` does **not** prove authentication.
- **Auth Verification & Nuxt Inspector Fixes:**
  - Updated `SessionCookieManager.syncFromWebView()` to stop blindly setting `AuthState.AUTHENTICATED` when `cookieCount > 0`; added `markAuthenticated()` / `markUnauthenticated()`.
  - Added `BbsHttpClient.verifyAuthenticatedHome()` checking that `/home` stays on `/home` (not `/login`), called on cold start in `EntryAbility` and on manual verification in `LoginWebViewView`.
  - Added auto-completion in `LoginWebViewView.onPageEnd` strictly when landing on `https://bbs.pku.edu.cn/home`.
  - Extended `M02StructureReport` & `HtmlStructureInspector` to detect `isLoginRedirect`, `hasNuxtData`, `nuxtDataByteLength`, and redacted `__NUXT_DATA__` object **key names only** (never values/PII).
- **Native HarmonyOS Design System Upgrade & Flash-Bug Fix:**
  - Created `docs/DESIGN_SYSTEM.md` documenting verified `sys.color.*` tokens, `sys.symbol.*` `SymbolGlyph` icons, `20vp` inset cards, capsule controls, and `BlurStyle.COMPONENT_THICK` bottom `Tabs`.
  - Redesigned `UnofficialBanner`, `DisclaimerView`, `LoginWebViewView`, `SpikeDiagnosticsView`, `SettingsView`, and `pages/Index.ets` using native HarmonyOS tokens & icons.
  - Fixed button flash/blink in `SpikeDiagnosticsView`: replaced layout-shifting conditional status text with a fixed-height `32vp` status row (`LoadingProgress()`) and removed `.enabled()` opacity toggling across sibling rows (guarding re-entrancy inside `onClick`).
- **Verification:**
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL`** (7.2 s, fixed 1 `TabItemBuilder` `Resource` overload).
  - Offline script `verify_native_ui.js`: **PASS** (Nuxt key redaction, zero `.enabled()` blink, `base`/`zh_CN` key parity, `0` password inputs & `0` hardcoded Chinese literals across 28 `.ets` files).
  - Deployed to `Mate 90 Pro` Emulator (`hdc install -r`), confirmed `Cookie sync complete: count=2 state=unauthenticated` (guest cookies properly detected as unauthenticated!), and visually inspected screenshot of the redesigned native HarmonyOS login screen.

### Technical decisions
- **System tokens first:** Switched from custom hex palettes to official HarmonyOS `sys.color.*` and `sys.symbol.*` tokens verified in SDK `sysResource.js`.
- **Keep `HdsNavigation` ready for M1.3+:** Verified `@kit.UIDesignKit` (`HdsNavigation`, `ScrollEffectType.COMMON_BLUR`) is installed in SDK `26.0.1` and ready to add dynamic scroll-blur title bars once real Top Ten / Board feeds land.

### Problems / blockers
- Because the user had logged out at the end of M0.1, Probe #5 ran with guest cookies and redirected to `/login`. Waiting on one fresh PKU IAAA login + Probe #5 on `/home` to capture the authenticated Nuxt structure & routes.

### Next steps
1. User logs in via PKU IAAA on the updated `Mate 90 Pro` app (auto-enters main shell on `/home`).
2. User taps **5. 运行 M0.2 结构探测 (/home)** (and optionally 1–2 discovered Board/Thread links) and replies `"Done, read hilog"`.
3. Inspect redacted `[M02]` output (`ROUTES`, `NUXT_KEYS`, `API_HINTS`, `LANDMARKS`, `SKEL`), document verified M0.2 contracts, and build real `data/bbs_datasource` adapters + native HarmonyOS Top Ten / Boards / Thread Detail UI.

### Files changed
- `docs/DESIGN_SYSTEM.md` — Created native HarmonyOS Design System spec.
- `docs/spikes/01-iaaa-webview-cookie-spike.md` — Recorded M0.2 unauthenticated signature & Nuxt/guest-cookie findings.
- `commons/common_core/src/main/ets/model/BbsModels.ets` — Extended `M02StructureReport`.
- `commons/common_network/src/main/ets/cookie/SessionCookieManager.ets` — Stopped blind auth promotion on guest cookies.
- `commons/common_network/src/main/ets/inspect/HtmlStructureInspector.ets` — Added redacted `__NUXT_DATA__` key extraction & `isLoginRedirect`.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets` — Added `verifyAuthenticatedHome()` and Nuxt `[M02]` logging.
- `commons/common_ui/*` — Updated `DesignTokens` and `UnofficialBanner` to native HarmonyOS tokens & `SymbolGlyph`.
- `entry/src/main/resources/{base,zh_CN}/element/string.json`, `entry/src/main/ets/entryability/EntryAbility.ets`, `entry/src/main/ets/views/*`, `entry/src/main/ets/pages/Index.ets` — Upgraded to native HarmonyOS UI & fixed diagnostics flash/blink.
- `DEVLOG.md` — Added this entry.

### Open questions
- Authenticated `/home` structure: does PKU BBS populate Top Ten / Boards via `__NUXT_DATA__` SSR payload, JSON API calls, or server-rendered HTML?

---

## 2026-12-26 — M0.1 PASSED & Phase 0 M0.2 Redacted Structure Inspector Deployed

### Date
2026-12-26

### Goal
- Record verified Phase 0 M0.1 results across `PRD.md`, `ARCHITECTURE.md`, and `docs/spikes/01-iaaa-webview-cookie-spike.md`.
- Tighten `HostAllowlist.isWebLoginUrlAllowed` to the exact verified SSO host pair (`bbs.pku.edu.cn`, `iaaa.pku.edu.cn`).
- Build and deploy the Phase 0 M0.2 privacy-safe HTML structure inspector + cookie-free unauthenticated/expiry probe on `Mate 90 Pro` Emulator.

### Completed
- Recorded M0.1 **PASS** findings (redacted only):
  - Verified WebView login hosts: `bbs.pku.edu.cn`, `iaaa.pku.edu.cn`.
  - Captured cookie names: `PHPSESSID`, `_Host-bbs_session`.
  - Authenticated RCP Probe #1: `HTTP 200`, `text/html`, `49,945` bytes, `cookieAttached=true`, `Final: https://bbs.pku.edu.cn/home`.
  - Cold-start persistence (`saveCookieAsync` → kill & relaunch): **PASS**.
  - Logout wipe (`clearAllCookiesSync` + `saveCookieAsync`): **PASS**.
- Tightened `HostAllowlist.ets` (removed `*.pku.edu.cn` wildcard; added `PKU_IAAA_HOST`, `PKU_BBS_HOME_URL`, and `resolveBbsRelativePath`).
- Added `M02StructureReport` (`common_core`), pure offline-tested `HtmlStructureInspector` (`common_network`), `BbsHttpClient.inspectStructure(url)`, and `UnauthenticatedHttpClient.probeUnauthenticatedGet(url)`.
- Added externalized Chinese UI strings (`base` & `zh_CN`) and wired Buttons #4 and #5 + clickable single-tap sample-path chips into `SpikeDiagnosticsView.ets`.
- Verified build & checks:
  - `hvigorw.bat assembleHap`: **`BUILD SUCCESSFUL`** (8.9 s).
  - Offline checks: tightened allowlist, relative path safety, route masking, PII-free skeleton redaction, string key parity — **PASS**.
  - Static audit: `0` password inputs, `0` hardcoded Chinese literals in `.ets` files.
- Re-launched `Mate 90 Pro` Emulator, installed updated HAP (`hdc install -r`), launched `EntryAbility` — confirmed `Cookie sync complete: count=2` (session persisted across emulator restart + upgrade!).

### Technical decisions
- **Zero raw text or PII in M0.2 diagnostics:** `HtmlStructureInspector` masks numeric path segments and all query values, replaces every HTML text node with `[T]`, and caps skeleton previews at 300 chars while logging chunked `[M02]` lines to `hilog` tag `PKUBBS`.
- **No AssetStore cookie mirroring needed for cold start:** Confirmed M0.1 persistence works directly via ArkWeb `saveCookieAsync()` + `fetchCookieSync()` on startup.

### Problems / blockers
- Waiting on user to trigger Probe #4 (unauthenticated `/home`) and Probe #5 (M0.2 structure inspect of `/home` plus 1–2 discovered Board/Thread/Search links) on the running `Mate 90 Pro` Emulator.

### Next steps
1. Pull or receive redacted `[M02]` output for `/home` and 1–2 discovered internal entries + Probe #4 unauthenticated signature.
2. Document verified M0.2 contracts in `docs/spikes/01-iaaa-webview-cookie-spike.md` and `PRD.md` / `ARCHITECTURE.md`.
3. Create `data/bbs_datasource` adapters and Phase 1 M1.2–M1.4 real UI for Top Ten, Board Directory, Board Thread List, Thread Detail/Replies, Search, and Local Favorites.

### Files changed
- `docs/spikes/01-iaaa-webview-cookie-spike.md`, `PRD.md`, `ARCHITECTURE.md` — Reconciled verified M0.1 findings.
- `commons/common_core/src/main/ets/model/BbsModels.ets`, `commons/common_core/Index.ets` — Added `M02StructureReport`.
- `commons/common_network/src/main/ets/security/HostAllowlist.ets` — Tightened to exact verified hosts + added `resolveBbsRelativePath`.
- `commons/common_network/src/main/ets/inspect/HtmlStructureInspector.ets` — Added redacted structural analyzer.
- `commons/common_network/src/main/ets/client/BbsHttpClient.ets`, `commons/common_network/Index.ets` — Added `inspectStructure` and `probeUnauthenticatedGet`.
- `entry/src/main/resources/base/element/string.json`, `entry/src/main/resources/zh_CN/element/string.json`, `entry/src/main/ets/views/SpikeDiagnosticsView.ets` — Wired M0.2 Buttons #4 & #5 and sample-entry chips.
- `DEVLOG.md` — Added this entry.

### Open questions
- M0.2: Exact unauthenticated/expired signature at `/home`, and verified route/DOM/API structure for Top Ten, Boards, Thread List, Thread Detail/Replies, Attachments, and Search.

---

## 2026-12-26 — Emulator Boot, Unsigned HAP Install & Launch Verification (`Mate 90 Pro`)

### Date
2026-12-26

### Goal
- Inspect the user's installed DevEco CLI and Emulator images, build with explicit `targetSdkVersion`, boot the Phone Emulator, install `io.github.vdmont.pkubbs_unofficial`, launch `EntryAbility`, and verify the first-launch Unofficial Client Disclaimer renders cleanly so the user can proceed to PKU IAAA login.

### Completed
- Inspected CLI tools:
  - Confirmed `devecocli.cmd` (`@deveco/deveco-cli`) is missing its platform implementation package `@deveco/deveco-cli-common/dist/cli.js`, so used DevEco Studio's native `Emulator.exe`, `hdc.exe`, and `hvigorw.bat` instead.
  - Discovered 4 pre-configured emulators (`Mate 90 Pro` phone, `Mate X8` foldable, `MateBook Pro` 2in1, `MatePad Pro 13` tablet) running `HarmonyOS 7.0.0(26.0.1)`.
- Added `"targetSdkVersion": "26.0.1"` to `build-profile.json5` and rebuilt `entry-default-unsigned.hap` (`BUILD SUCCESSFUL`).
- Launched **`Mate 90 Pro`** Emulator (WHPX operational, connected via `hdc` as `127.0.0.1:5555`).
- Verified `hdc install entry-default-unsigned.hap` succeeds directly on the HarmonyOS `7.0.0(26.0.1)` Emulator (`msg:install bundle successfully`).
- Launched `EntryAbility` (`aa start -a EntryAbility -b io.github.vdmont.pkubbs_unofficial`).
- Verified clean startup in `hilog -x -T PKUBBS` (zero errors):
  - `EntryAbility onCreate` → `onWindowStageCreate` → `AppPreferencesStore initialized` → `Cookie sync complete: count=0` → `Loaded pages/Index`.
- Captured and visually inspected Emulator screenshot: first-launch **非官方客户端声明** (`DisclaimerView`) renders cleanly on `Mate 90 Pro`.

### Technical decisions
- **Unsigned HAP on Emulator:** Because HarmonyOS `7.0.0(26.0.1)` Emulator accepts unsigned debug HAPs via `hdc install`, no throwaway local keystore/profile was needed (leaving `signing/` untouched). Note: physical HarmonyOS phones will still require DevEco Studio signing config.
- **Stop at user auth gate:** Did not tap past the disclaimer or login screen — left `Mate 90 Pro` running cleanly for the user to sign in with their own PKU IAAA account.

### Problems / blockers
- Global `devecocli` installation is missing `@deveco/deveco-cli-common` (non-blocking since native DevEco Studio tools work directly).
- Waiting on user to tap **我已知晓并继续**, complete PKU IAAA WebView login, run the M0.1 probes in **M0.1 诊断控制台**, and share redacted findings.

### Next steps
1. User taps **我已知晓并继续** → logs into PKU IAAA inside WebView → taps **同步 Cookie 并验证** → runs M0.1 Probes #1, #2, and #3.
2. User shares back redacted M0.1 observations (redirect hostnames without `?query`, cookie **names only**, HTTP status/`Content-Type`/byte count, persistence & logout pass/fail).
3. Move into Phase 0 M0.2 (authenticated read endpoint discovery) and Phase 1 M1.2–M1.4 real data adapters.

### Files changed
- `build-profile.json5` — Added `"targetSdkVersion": "26.0.1"`.
- `DEVLOG.md` — Logged Emulator launch, install, `hilog` check, and screenshot verification.

### Open questions
- Phase 0 M0.1 live Emulator results (PKU IAAA redirect hostnames, cookie names, `HttpOnly` visibility, `rcp` probe status/content-type, cold-start persistence, logout wipe).

---

## 2026-12-26 — M1.1 Project Skeleton & Phase 0 M0.1 PKU IAAA WebView/Cookie Spike Harness

### Date
2026-12-26

### Goal
- Promote `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` to v1.0 Approved following explicit user sign-off.
- Build the initial compiling DevEco Studio `26.0.1` / HarmonyOS `6.0.0(20)`+ Stage-model project skeleton (`io.github.vdmont.pkubbs_unofficial`) with MIT license, layered foundation HARs, strict i18n/security boundaries, Light/Dark themes, and the interactive Phase 0 M0.1 PKU IAAA WebView/Cookie diagnostic harness.

### Completed
- Promoted `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` headers to `v1.0 — Approved (2026-12-26)`.
- Created root open-source & spike docs: `LICENSE` (MIT), `.gitignore`, `README.md`, and `docs/spikes/01-iaaa-webview-cookie-spike.md`.
- Generated neutral original placeholder PNG icons (`app_icon.png`, `startIcon.png`, `background.png`, `foreground.png` + `layered_image.json`) — zero PKU trademarks.
- Created 4 layered foundation HAR modules (`commons/common_core`, `commons/common_network`, `commons/common_storage`, `commons/common_ui`) and `entry` HAP (`deviceTypes: ["phone"]`, `compatibleSdkVersion: "6.0.0(20)"`).
- Implemented core foundations:
  - `common_core`: `AppError`, `SafeLogger` (with `redactSensitiveText` + `sanitizeUrlForLog`), `BreakpointHelper`, `SessionStatus` / `SpikeProbeResult` / `BbsRepository` contracts, reserved `TranslationProvider` / `NoOpTranslationProvider` port.
  - `common_network`: `HostAllowlist`, `ConcurrencyGate` / `TokenBucket` / `RetryPolicy` (0 auto-retries on non-GET), `SessionCookieManager` (UI-thread `WebCookieManager` bridge), and strictly separated `BbsHttpClient` (`https://bbs.pku.edu.cn` only) vs. `UnauthenticatedHttpClient` (zero cookies).
  - `common_storage`: `AppPreferencesStore` (`@kit.ArkData` `preferences` bound to `ApplicationContext`).
  - `common_ui`: `DesignTokens` and `UnofficialBanner`.
  - `entry`: `EntryAbility` (dynamic `windowSizeChange` breakpoint updates, theme & font scale bootstrap, WebEngine init), `DisclaimerView` (first-launch gate), `LoginWebViewView` (hardened PKU IAAA WebView), `SpikeDiagnosticsView` (redacted-only M0.1 verification console), `SettingsView` (working Light/Dark/System theme & S–XL font scale controls, MIT/unofficial about), and split-ready `Navigation` 4-tab shell (`Index.ets`).
- Verified builds & audits:
  - `ohpm install --all`: exit code `0` (48 ms).
  - `hvigorw.bat assembleHap --mode module -p product=default -p buildMode=debug --no-daemon`: **`BUILD SUCCESSFUL`** (generated `entry/build/default/outputs/default/entry-default-unsigned.hap`).
  - Static audit across 27 `.ets` files: `0` password input fields, `0` hardcoded Chinese literals (100% `$r('app.string.*')`), only `https://bbs.pku.edu.cn` root URL referenced.
  - Offline logic & resource parity script: **29/29 passed** (host allowlist, redirect safety, log redaction, retry policy, breakpoints, `base`/`zh_CN` string parity, `base`/`dark` color parity).

### Technical decisions
- **ArkTS strict compliance:** Fixed `arkts-no-props-by-index` in `BbsHttpClient.ets` by reading `rcp.ResponseHeaders` through `Object.entries()` and extracting cookie names via `response.cookies` + header helper.
- **No fabricated endpoints:** Left Top Ten / Boards / Favorites tabs as honest placeholders pending Phase 0 M0.1/M0.2 live Emulator verification.
- **Offline verification tooling:** Kept `oh-package.json5` free of remote network packages for fast offline builds; ran local pure-logic assertions cleanly via DevEco's bundled Node.js.
- **No auto-commit:** Left workspace uncommitted for user review before creating the initial Git commit.

### Problems / blockers
- Minor non-blocking Hvigor warnings noted: `targetSdkVersion` not explicitly pinned in `build-profile.json5` (defaults to `compileSdkVersion`), `oh-package.json5` `file:` name mismatch warning for `@pkubbs/*` scoped names, and expected unsigned HAP notice (`hos_hap` signing happens in DevEco Studio when running on Emulator/device).
- Waiting on user to run the built app on the **DevEco Studio Phone Emulator** to complete Phase 0 M0.1 (`docs/spikes/01-iaaa-webview-cookie-spike.md`) and share redacted findings.

### Next steps
1. User opens workspace in DevEco Studio `26.0.1`, enables Emulator auto-signing, and executes the M0.1 checklist in `docs/spikes/01-iaaa-webview-cookie-spike.md`.
2. Record verified PKU IAAA redirect hosts, cookie names, cold-start persistence, and logout wipe results (redacted only).
3. Perform Phase 0 M0.2 authenticated endpoint discovery (`Top Ten`, `Boards`, `Thread Detail`, `Search`), update `PRD.md` / `ARCHITECTURE.md` with verified specs, and implement real `data/bbs_datasource` adapters (M1.2–M1.4).

### Files changed
- `PRD.md`, `ROADMAP.md`, `ARCHITECTURE.md` — Promoted to `v1.0 — Approved`.
- `LICENSE`, `.gitignore`, `README.md`, `docs/spikes/01-iaaa-webview-cookie-spike.md` — Created root project & spike docs.
- `build-profile.json5`, `hvigorfile.ts`, `hvigor/hvigor-config.json5`, `oh-package.json5`, `AppScope/*` — Created DevEco Studio `26.0.1` workspace & app config.
- `commons/common_core/*`, `commons/common_network/*`, `commons/common_storage/*`, `commons/common_ui/*` — Created 4 foundation HAR modules.
- `entry/*` — Created Entry HAP, semantic Light/Dark colors, 100% externalized `zh_CN` strings, UI views, and Phase 0 M0.1 diagnostic console.
- `DEVLOG.md` — Added this milestone entry.

### Open questions
- Phase 0 M0.1 live Emulator results: PKU IAAA redirect hostnames, cookie names, `HttpOnly` visibility via `fetchCookieSync`, cold-start persistence, and authenticated `bbs.pku.edu.cn` probe status/content-type.

---

## 2026-12-26 — Finalized Planning Package (v1.0 Candidate) & Toolchain Version Verification

### Date
2026-12-26

### Goal
- Lock the user's final 3 product decisions (`bundleName`, MVP Chinese-only + i18n/translation ports, MIT license) into `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` as v1.0 Candidates ready for explicit sign-off.
- Verify local Hvigor toolchain versions inside `C:\Program Files\Huawei\DevEco Studio\tools\hvigor`.

### Completed
- Verified local Hvigor build plugin version: `@ohos/hvigor` & `@ohos/hvigor-ohos-plugin` **`6.26.22`**.
- Updated `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` to **v1.0 Candidate**:
  - Locked `bundleName`: `io.github.vdmont.pkubbs_unofficial`.
  - Locked open-source license: **MIT**.
  - Simplified MVP scope to **Simplified Chinese (`zh_CN`) UI & content only**, retaining strict `$r('app.string.*')` i18n hygiene and a reserved `TranslationProvider` port in `common_core` while deferring multilingual UI (`en`/`ko`/`ja`) and concrete translation services to Phase 3.
  - Cleared all user-decision open questions; only Phase 0 technical `[Needs Verification]` spikes remain.

### Technical decisions
- **Lean MVP boundary:** Deferring concrete translation services and `common_translation` to Phase 3 eliminates third-party API configuration friction from MVP while keeping the i18n and translation port architecture intact from Day 1.
- **No premature implementation:** Strictly held off creating application code, `LICENSE`, or Git commits until the user explicitly approves `PRD.md` and `ROADMAP.md`.

### Problems / blockers
- None — awaiting the user's explicit approval of `PRD.md` and `ROADMAP.md` before proposing the Phase 0 spike plan and initial DevEco Studio project skeleton.

### Next steps
1. Obtain explicit user approval of `PRD.md` and `ROADMAP.md` (v1.0 Candidate).
2. Propose the Phase 0 spike plan (`M0.1` PKU IAAA WebView/Cookie spike + `M0.2` authenticated read endpoint feasibility) and the first DevEco Studio `26.0.1` project skeleton plan.

### Files changed
- `PRD.md` — Finalized as v1.0 Candidate with locked `bundleName`, MIT license, and Chinese-first MVP + i18n/translation port scope.
- `ROADMAP.md` — Finalized as v1.0 Candidate shifting multilingual UI & translation module to Phase 3 (`M3.1`).
- `ARCHITECTURE.md` — Finalized as v1.0 Candidate with `io.github.vdmont.pkubbs_unofficial`, Hvigor `6.26.22`, and reserved `TranslationProvider` port in `common_core`.
- `DEVLOG.md` — Logged v1.0 Candidate finalization and Hvigor version check.

### Open questions
- Explicit user sign-off on `PRD.md` and `ROADMAP.md` (v1.0 Candidate) to proceed to Phase 0 and the skeleton proposal.

---

## 2026-12-26 — DevEco Studio 26.0.1 SDK Audit & Planning Package Revision (v0.2)

### Date
2026-12-26

### Goal
- Inspect the user's local DevEco Studio installation (`C:\Program Files\Huawei\DevEco Studio`) to verify exact SDK/API versions and available Kits.
- Incorporate the user's answers (HarmonyOS 6.0+, PKU IAAA login requirement, open-source focus, CN/EN MVP + KO/JA later + content translation, phone-first with Pad/2-in-1/PC ports, Emulator-first, Git initialized) into `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` (v0.2).

### Completed
- Audited `C:\Program Files\Huawei\DevEco Studio`:
  - Confirmed **DevEco Studio `26.0.1.450`** and installed SDK **`HarmonyOS 26.0.1` (API 26, Release)**.
  - Verified `WebCookieManager` (`fetchCookieSync`, `configCookieSync(..., includeHttpOnly)`, `saveCookieAsync`, `clearAllCookiesSync`) and `@kit.RemoteCommunicationKit` (`rcp`) availability.
  - Confirmed **no built-in general text-translation Kit** exists in the installed `HarmonyOS 26.0.1` SDK (`@kit.NaturalLanguageKit` only supports entity extraction and word segmentation).
- Confirmed workspace Git initialization (`git status` shows `master` branch with 4 untracked planning docs).
- Updated `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` to Draft v0.2:
  - Promoted **Read-Only PKU IAAA WebView Login + Cookie Management** to mandatory MVP (P0) since guests cannot read PKU BBS content.
  - Documented legal HarmonyOS `bundleName` rules (3+ dot-separated segments, no hyphens — explaining why `pkubbs-harmony-unofficial` is invalid).
  - Added **CN (default) / EN MVP localization** (with KO/JA later) and pluggable `common_translation` architecture with RDB cache and strict cookie isolation.
  - Added **Pad / 2-in-1 / PC portability ports** (`BreakpointManager`, split-ready `Navigation`, fluid layouts) to the phone-first MVP foundation.

### Technical decisions
- **SDK target:** Lock minimum `compatibleSdkVersion: "6.0.0(20)"` (HarmonyOS 6.0, API 20) while compiling against installed `HarmonyOS 26.0.1` (API 26).
- **Security boundary on Edge cookies:** Explicitly decided **not** to extract cookies from the user's PC Edge browser profile; Phase 0 spikes will log in cleanly inside the DevEco Studio Emulator WebView (or inspect user-redacted DevTools HARs).
- **Translation isolation:** Separated `BbsHttpClient` (PKU BBS cookies only) from `UnauthenticatedHttpClient` (external translation providers / media) so PKU BBS cookies can never leak to translation services; user API keys (if BYO provider is chosen) belong in `@kit.AssetStoreKit`.

### Problems / blockers
- HarmonyOS 26.0.1 SDK lacks a built-in general text-translation API, requiring a user decision on the MVP translation provider approach (BYO user-configured API vs. deferring provider wiring to Phase 1.5/2 while shipping CN/EN UI + system select-to-translate first).
- Waiting on user selection of legal `bundleName`, open-source license, translation provider preference, and explicit approval of `PRD.md` + `ROADMAP.md` before starting Phase 0 spikes and proposing the project skeleton.

### Next steps
1. Present DevEco Studio SDK audit findings, `bundleName` correction, Edge cookie security explanation, v0.2 summary, and the 3 remaining questions to the user.
2. Lock v1.0 of `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md` once approved.
3. Begin Phase 0 (`M0.1` PKU IAAA WebView/Cookie spike + `M0.2` endpoint feasibility) and propose the first implementation plan & DevEco project skeleton.

### Files changed
- `PRD.md` — Revised to Draft v0.2 with confirmed user decisions, SDK target, mandatory PKU IAAA WebView login, CN/EN + translation scope, and Pad/2-in-1/PC hooks.
- `ROADMAP.md` — Revised to Draft v0.2 aligning Phase 0–3 milestones with PKU IAAA login, Emulator-first testing, KO/JA localization, and Pad/2-in-1/PC expansion.
- `ARCHITECTURE.md` — Revised to Draft v0.2 with verified HarmonyOS 26.0.1 SDK APIs, legal `bundleName` rules, `common_translation` module, separated HTTP clients, and `BreakpointManager` multi-device ports.
- `DEVLOG.md` — Added v0.2 audit and planning revision entry.

### Open questions
- Preferred legal HarmonyOS `bundleName` (3+ dot segments, no hyphens)?
- Preferred MVP content translation strategy (BYO user-configured API + local cache vs. CN/EN UI + system select-to-translate first and provider integration in Phase 1.5/2)?
- Preferred open-source license (e.g., MIT or Apache-2.0) and explicit approval of `PRD.md` & `ROADMAP.md` to enter Phase 0?

---

## 2026-12-26 — Initial Repository Inspection & Discovery/Planning Package (v0.1)

### Date
2026-12-26

### Goal
- Inspect the workspace repository state without writing application code.
- Produce the initial discovery and planning package (`PRD.md`, `DEVLOG.md`, `ROADMAP.md`, `ARCHITECTURE.md`) with explicit assumptions and `[Needs Verification]` gates for all unknown PKU BBS behaviors.

### Completed
- Inspected `c:\Users\Vale_de_Mont\Workspace\OpenSourceDev\PKUBBS-harmony`: confirmed the directory is empty (`0` files, not yet initialized as a Git repository).
- Drafted `PRD.md` (v0.1) covering positioning, target users, MVP/P1/P2 scope, 8 core user flows, functional/non-functional requirements, risks, MVP acceptance criteria, and explicit assumptions (`A-01`–`A-12`).
- Drafted `DEVLOG.md` with reusable template and this initial entry.
- Drafted `ROADMAP.md` defining Phases 0–3 with small incremental milestones, deliverables, exit criteria, and risks.
- Drafted `ARCHITECTURE.md` defining HarmonyOS NEXT Stage module layout, `rcp` networking, `WebCookieManager` cookie bridge, storage/cache tiers, adapter-based BBS data source strategy, rate limiting, security boundaries, and offline fixture testing strategy.

### Technical decisions
- **Read-only MVP first:** Kept posting/replying in P1 (Phase 2) to minimize account-safety, CSRF, and write-retry risks while stabilizing data adapters and reading UX first.
- **Zero invented APIs:** Marked all PKU BBS endpoints, cookie attributes, pagination formats, and access rules as `[Needs Verification]` and routed them into Phase 0 spikes.
- **HarmonyOS NEXT networking & cookie bridge:** Selected `@kit.RemoteCommunicationKit` (`rcp`) with custom interceptors paired with `@kit.ArkWeb` (`WebCookieManager`) for WebView login cookie sync, recognizing that ArkWeb and RCP maintain separate cookie stores and `WebCookieManager` calls must run on the UI thread.
- **Parser strategy:** Avoided Node-dependent DOM scrapers (e.g., `cheerio`) due to ArkTS strict AOT runtime constraints; proposed verifying structured JSON/XHR endpoints first, falling back to a lightweight pure-ArkTS parser running on `TaskPool`.

### Problems / blockers
- No live verification of `bbs.pku.edu.cn` endpoints, guest access boundaries, off-campus reachability, or WebView login/SSO redirects has been performed yet (intentionally deferred to Phase 0 after user approval).
- Target HarmonyOS NEXT API level, DevEco Studio version, test account/campus network access, and distribution intent are pending user confirmation.

### Next steps
1. Collect user answers to clarifying questions and feedback on the drafted `PRD.md`, `ROADMAP.md`, and `ARCHITECTURE.md`.
2. Finalize v1.0 of `PRD.md` and `ROADMAP.md` upon user approval.
3. Propose the Phase 0 spike execution plan and initial HarmonyOS NEXT Stage project skeleton (only after explicit approval).

### Files changed
- `PRD.md` — Created initial draft (v0.1).
- `DEVLOG.md` — Created log template and initial discovery entry.
- `ROADMAP.md` — Created phased iteration roadmap (v0.1).
- `ARCHITECTURE.md` — Created HarmonyOS NEXT architecture proposal (v0.1).

### Open questions
- Target HarmonyOS NEXT API version and DevEco Studio version?
- Does the user have a PKU BBS account and campus/VPN access for Phase 0 live verification spikes?
- Is MVP intended strictly for personal/open-source use or also AppGallery submission?
- Should MVP include read-only WebView login from day one, or only if Phase 0 shows guest access is insufficient for core reading?
