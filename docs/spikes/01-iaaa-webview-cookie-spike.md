# Phase 0 Spike Worksheet — M0.1 (PKU IAAA WebView & Cookie) & M0.2 (Read Endpoints)

> **Status:** M0.1 PASSED (2026-12-26) — Ready for M0.2 Structure Discovery  
> **Created:** 2026-12-26  
> **Strict Privacy Rule:** **NEVER** paste cookie values, `Set-Cookie` values, session tokens, PKU IAAA ticket query strings, student IDs, passwords, or private messages into this file or Git history. Record **hostnames, paths, HTTP status codes, content-types, and cookie NAMES only**.

---

## M0.1 — Emulator Runbook: PKU IAAA WebView Login & Cookie Bridge

### Prerequisites
1. Open the workspace root in **DevEco Studio `26.0.1`**.
2. Start a **HarmonyOS 6.0+ Phone Emulator** with internet access.
3. Click **Run (`entry`)** to install and launch `io.github.vdmont.pkubbs_unofficial`.

### Verification Steps
1. **Unofficial Disclaimer Gate**
   - Confirm the first-launch Unofficial Client Disclaimer appears and requires tapping **我已知晓并继续**.
   - Kill and relaunch the app: confirm the disclaimer is skipped (persisted in `preferences`).
2. **PKU IAAA WebView Login**
   - Confirm `https://bbs.pku.edu.cn` loads inside the hardened WebView.
   - Sign in using your PKU IAAA account natively inside the WebView.
   - Record every **hostname + path** (without `?query`) shown in the **安全导航轨迹** section.
   - Confirm whether any legitimate PKU SSO redirect was unexpectedly blocked by `HostAllowlist.isWebLoginUrlAllowed`.
3. **Cookie Capture (`WebCookieManager.fetchCookieSync`)**
   - After returning to `bbs.pku.edu.cn`, tap **同步 Cookie 并验证**.
   - Record cookie **count** and **names only** (never values!).
4. **RCP Authenticated Request Probe**
   - Open the **M0.1 诊断控制台** and tap **1. 测试 RCP 携带 Cookie 请求 bbs.pku.edu.cn**.
   - Record HTTP status code, final sanitized URL, `Content-Type`, response byte size, detected format (`html` / `json` / `other`), `Set-Cookie` names (if any), and whether `cookieHeaderAttached = true`.
   - Confirm whether the response looks authenticated (not a login redirect).
5. **Cold-Start Persistence**
   - Tap **2. 持久化 Cookie 到磁盘 (`saveCookieAsync`)**.
   - Fully close/terminate the app in the Emulator, then relaunch.
   - Record whether the app remembers your authenticated cookie session immediately and passes Probe #1 again.
6. **Complete Logout Wipe**
   - Tap **3. 退出登录并清空全部 Cookie**.
   - Confirm you are returned to the login screen, cookie count drops to `0`, and relaunching stays logged out.

### M0.1 Findings Table *(Verified on `Mate 90 Pro` HarmonyOS `7.0.0(26.0.1)` Emulator — redacted only!)*

| Check | Expected | Observed | Pass/Fail |
| :--- | :--- | :--- | :--- |
| Initial `https://bbs.pku.edu.cn` load | Loads login/entry page over HTTPS | Loaded cleanly over HTTPS | PASS |
| PKU IAAA redirect hostnames (no query!) | Allowlisted `*.pku.edu.cn` hosts | `bbs.pku.edu.cn`, `iaaa.pku.edu.cn` (exact pair; allowlist tightened) | PASS |
| Blocked legitimate SSO redirect? | None | None | PASS |
| Cookie count & **names only** | Non-empty session cookie names | `2` cookies: `PHPSESSID`, `_Host-bbs_session` | PASS |
| `HttpOnly` cookies visible via `fetchCookieSync`? | Yes (or note need for AssetStore mirror) | Yes — RCP authenticated GET succeeded with `fetchCookieSync` alone (no AssetStore mirror needed) | PASS |
| RCP Probe HTTP status & `Content-Type` | `200`, `text/html` or `application/json` | `HTTP 200`, `text/html` (`html`), `49,945` bytes, `Final: https://bbs.pku.edu.cn/home` | PASS |
| RCP Probe `cookieHeaderAttached` | `true` | `true` | PASS |
| Cold-start persistence after app kill | Session restored & Probe passes | Restored across kill & relaunch via `saveCookieAsync()` | PASS |
| Logout wipe (`clearAllCookiesSync` + `saveCookieAsync`) | Cookie count `0`, stays signed out on relaunch | Wiped cleanly and remained signed out | PASS |
| Unauthenticated/expired signature | Exact status/redirect pattern | **`HTTP 200`, `Final: https://bbs.pku.edu.cn/login`, `text/html`, `15,436` bytes (`body.login-page`)** | PASS |

### Key M0.2 Platform Architecture Discoveries (2026-12-26)
- **Web Framework:** `bbs.pku.edu.cn` runs **Nuxt** SSR (`/_nuxt/zGgh0EIK.js`).
- **Guest Cookie Gotcha:** Visiting `/login` issues **guest** `PHPSESSID` and `_Host-bbs_session` cookies (`count=2`). Therefore `cookieCount > 0` does **not** prove authentication — session validity must be verified by checking that `GET https://bbs.pku.edu.cn/home` stays on `/home` rather than redirecting to `/login`.
- **Authenticated `/home` SSR Findings (verified via `hilog` tag `PKUBBS`):**
  - Response: `HTTP 200`, `Final: https://bbs.pku.edu.cn/home`, `text/html;charset=utf-8`, `49,921` bytes, `loginRedirect=false`, `nuxt=true` (`9,329` bytes of `__NUXT_DATA__` payload).
  - Script bundle: `/_nuxt/zGgh0EIK.js`.
  - Verified routes: `/home`, `/favorites`, `/boards`, and `/boards/<BoardSlug>` (examples: `AcademicInfo`, `CampusInfo`, `CanteenDorm`, `Computer`, `EECS`, `Feeling`, `Finance`, `Intern`, `Job`, `LostFound`, `Love`, `PKULibrary`, `PKU_Suggest`, `Photography`, `PieBridge`, etc.).
  - Verified SSR DOM landmarks: `section.topic-block.big-ten` (Top Ten), `section.topic-block.hot-boards` (Hot Boards), `a.topic-link`, `a.post-link`, `div.search-box.bdwm-search-box` (`input.search-ipt`, `ul.search-result.keywords-result`), `nav#left-nav` (`a#tab_home`, `a#tab_favorite`, `a#tab_zone`), `span#icon-mail` (`span.notice-digit`).
  - Verified `__NUXT_DATA__` top-level key names (redacted sample, truncated alphabetically at `otp` before M0.2b): `boardName`, `boardSlug`, `boards`, `capabilities`, `corpus`, `csrf`, `data`, `engName`, `features`, `hotBoards`, `level`, `link`, `marks`, `name`, `nickname`, `onlineStatus`.
- **M0.2b Targeted Follow-Up:** Initial `ROUTES` list (`MAX_ROUTES=40`) filled with `/boards/A..R` and initial `SKEL[0..2]` captured `#detail-list` / `.search-box`. M0.2b upgrades `HtmlStructureInspector` to separate `NON_BOARD_ROUTES`, prioritize `section.topic-block.big-ten` / `hot-boards` skeletons, raise `MAX_NUXT_KEYS=100`, and diversify clickable sample chips (`/boards`, non-board thread links, and `/boards/<slug>`).

---

## M0.2 — Authenticated Read Endpoints Discovery Matrix

Verified live on `Mate 90 Pro` HarmonyOS `7.0.0(26.0.1)` Emulator (2026-12-26, redacted `[M02]` output only — zero post text, usernames, cookies, or tokens):

| Feature | Status | Endpoint / Path Pattern | Format (JSON/HTML) | Pagination | Notes / Quirks |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Session Verify / Current User | **Verified** | `GET /home` | Nuxt SSR HTML + `__NUXT_DATA__` (`9,338B`) | N/A | Unauth/guest redirects to `/login` (`HTTP 200`, `15,436B`, `body.login-page`); authed stays on `/home` (`49,992B`) |
| Top Ten (十大热门话题) | **Verified (M1.2/M1.3 wired)** | `GET /home` → `section.topic-block.big-ten` | Nuxt SSR HTML + `__NUXT_DATA__` (`topTen`, `hotBoards`) | N/A (`more-link`: `/hot-topics`) | `li` has `span.rank-digit`, `a.topic-link[href="/boards/<slug>"]`, `a.post-link[href="/topics/<num>"]` |
| Board Directory / Zones | **Verified (M1.2/M1.3 wired)** | `GET /boards` & `GET /boards?section=<val>` | Nuxt SSR HTML + `__NUXT_DATA__` (`5,386B`, `sections`, `groups`) | N/A | `div#boards-list.boards-wrapper.zones` → `div.board-block` with `/boards?section=<val>`, `span.name`, `a.inline-link[href="/boards/<slug>"]` |
| Board Thread List | **Verified (M1.2/M1.3 wired)** | `GET /boards/<BoardSlug>?page=<num>` | Nuxt SSR HTML + `__NUXT_DATA__` (`15,719B`, `board`, `items`, `paging`) | `?page=<num>` (`paging.page`, `paging.pages`) | `div.board-rows` → `div.board-row[.pinned]` with `a.row-link[href="/posts/<num>" or "/topics/<num>"]`, `div.row-title-text`, `div.row-author` |
| Board Highlights (精华区) | **Verified (route/keys)** | `GET /boards/<BoardSlug>/highlights` (`?directory=<num>`) | Nuxt SSR HTML + `__NUXT_DATA__` (`5,135B`) | Directory ID | `div.board-highlights` → `div.collection-list` → `div.collection-item` |
| Favorites (Web) | **Verified (route/keys)** | `GET /favorites` | Nuxt SSR HTML + `__NUXT_DATA__` (`4,925B`) | N/A | `div#favorites-list` → `div.favorite-block`; MVP uses local ArkData RDB favorites (M1.4) |
| Thread Detail & Replies | **Verified (M1.4 wired)** | `GET /topics/<num>` (`?page=<num>`) & `GET /posts/<num>` | Nuxt SSR HTML + `__NUXT_DATA__` (`3KB–19.7KB`, `posts` / `post`, `board`, `paging`) | `?page=<num>` (`paging.page`, `paging.pages`) | `div#page-post.reading-page` → `div.post-card`, `span.lz-tag`, `div.bbs-rich-content`; `/posts/<num>` links to full topic via `a.view-full-post` |
| Images / Attachments | **Verified (M1.4 wired)** | `GET /media/attachments/<num>` | Binary image/attachment (cookie-authenticated) | N/A | Fetched via `BbsHttpClient.getBytes()` strictly scoped to `https://bbs.pku.edu.cn`; rendered via `@kit.ImageKit` `PixelMap` + lightbox |
| Search (Boards / Threads) | `[Needs M1.5 Verification]` | `div.search-box.bdwm-search-box` (`input.search-ipt`) | TBD | TBD | Confirmed search widget on `/home`; check results route & rate-limit headers |
