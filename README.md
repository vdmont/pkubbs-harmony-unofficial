# PKUBBS for HarmonyOS (Unofficial)

> **Unofficial Notice:** This project is an **independent, unofficial, open-source third-party client** for Peking University BBS (`https://bbs.pku.edu.cn`). It is **not affiliated with, endorsed by, or maintained by Peking University or PKU BBS**.

[![Release](https://img.shields.io/badge/release-v1.0.0-0A59F7)](#quick-install)
[![Platform](https://img.shields.io/badge/HarmonyOS-6.0%2B%20%2F%207.0%2B-black)](#quick-install)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

A fast, native HarmonyOS NEXT client built with **ArkTS**, **ArkUI**, and the **Stage model** for **Phone, Foldable, Tablet, and 2-in-1 / PC** form factors.

---

## Overview

- **Bundle Name:** `io.github.vdmont.pkubbs_unofficial`
- **Version:** `1.0.0` (Full Phase 0–3 release)
- **License:** [MIT](LICENSE)
- **Target Platform:** Native HarmonyOS (`compatibleSdkVersion: 6.0.0(20)`, built with DevEco Studio `26.0.1.450` / HarmonyOS `26.0.1` API 26 SDK / Hvigor `6.26.22`)
- **Authentication:** Embedded ArkWeb login directly against `bbs.pku.edu.cn` / PKU IAAA unified identity verification with host-scoped Cookie management and automatic `Set-Cookie` sync. **Zero plaintext passwords handled or stored.**
- **Languages:** Simplified Chinese (`zh_CN`, default), English (`en_US`), Korean (`ko_KR`), Japanese (`ja_JP`), with `391` matched `$r('app.string.*')` keys + localized board directory + pluggable cookie-free content translation.

---

## Features (`v1.0.0`)

### Browsing & Discovery
- **Live Top Ten & Hot Boards** with instant cache-first rendering and startup `/home` prefetch hand-off.
- **Full Board Directory** covering all `214` boards across `6` zones with localized board/category names and instant filtering.
- **Flexible Board Feeds** with Continuous (`连续流`) & Paged (`分页`) modes and Time (`按时间`) / Hot (`按热度`) sorting.
- **3-Tab Search** — instant board search, offline cached/favorite full-text search, and scoped live BBS search.

### Rich Reading & Offline Math
- **Native Rich HTML Rendering** — bold, italic, underline, strikethrough, 16-color PKU ANSI foreground/background palette, blockquotes, syntax-cleaned code blocks, and safe links.
- **Offline KaTeX Formulas (`v0.16.21`, MIT)** — bundled locally (`546 KB`, zero external CDN calls) rendering both inline `$...$` / pre-rendered `.katex` and display `$$...$$` / `.bbs-math` formulas with automatic Light/Dark mode adaptation.
- **Tree & Timeline Reply Views** with OP-only filter, automatic quote deduplication in Tree mode, pull-to-refresh, and **Continuous** floor auto-loading by default (switchable to Paged in Settings).
- **Top-Right `···` Frosted-Glass Reading Tools Popover** — quick access to **Save Offline (`离线保存`)**, **Jump to Floor (`跳转楼层`)**, **Monospace Font (`等宽字体`)**, and **Translate Thread (`翻译本帖`)** with zero header clutter.
- **Inline Images & Full-Screen Lightbox** with authenticated BBS + cookie-free external image loading, `SaveButton` gallery export, and native `systemShare`.
- **Clean Reading Chrome** — full-bleed reading layout (the unofficial disclosure lives cleanly on First-Launch Disclaimer, Login, Launch Splash, and Settings → About).

### Posting, Replying & Floor Actions
- **Rich Markdown-to-BBS-HTML Composer** — Edit/Preview toggle with real offline KaTeX preview, formatting toolbar, 16-color swatch picker, and `PhotoViewPicker` multipart image uploads (`<= 4096 px` / `20 MB`).
- **Safety First** — local RDB draft auto-save, explicit Preview & Confirm modal, and **zero automatic retries on write requests** to prevent duplicate posts.
- **6-Action Frosted-Glass Radial Floor Wheel** — tap any floor for **Like**, **Dislike**, **Report**, **Reply**, **Reprint**, and **Add to Corpus**.
- **Edit & Delete Own Posts** — author-only frosted-glass **Edit (`编辑`) / Delete (`删除`)** bar alongside the radial wheel, loading clean raw TipTap source from `GET /api/content/posts/<postId>` and submitting via `POST /api/posts/<id>/revisions` or `/delete` with confirmation.

### Notifications, Offline Reading & Favorites
- **Native Notifications & Replies** — marks items read via `POST /api/notifications/<id>/open` and routes directly into native `ThreadDetailPage` / `BoardThreadsPage`.
- **Local & Server Favorites** — RDB bookmarks paired with `GET /favorites` import and `POST /api/boards/<slug>/favorite` sync.
- **Offline Reading Snapshots & Reading History** — save threads (text + disk images) for Airplane Mode reading and resume right at your last-read floor.
- **Deep Links** — opens `https://bbs.pku.edu.cn/topics/...`, `/posts/...`, and `/boards/...` links directly in-app.

### Multi-Device, Multilingual & Service Cards
- **Phone, Foldable, Tablet & 2-in-1 / PC** — adaptive `NavigationMode.Split`, persistent tab state across resizes, `SideNavigationRail`, Dark-Mode split placeholder, hover states, and keyboard shortcuts (`Ctrl+1–4`, `Ctrl+F`, `Ctrl+R`/`F5`, `Ctrl+←/→`, `Esc`).
- **Multilingual UI & Cookie-Free Translation** — instant `zh_CN` / `en_US` / `ko_KR` / `ja_JP` switching plus free online (MyMemory) and OpenAI-compatible BYO-key translation using `UnauthenticatedHttpClient` (API keys stored in `@kit.AssetStoreKit`).
- **HarmonyOS Desktop Service Cards (`@kit.FormKit`)** — `2×4` and `4×4` Light/Dark adaptive Top Ten snapshot cards with deep-link launch and automatic logout wipe.

### Auth & Session Persistence
- **One-Tap Keep-Signed-In IAAA Shortcut** — loads `https://bbs.pku.edu.cn/auth/iaaa?remember=1` inside the strictly allowlisted WebView (`bbs.pku.edu.cn` & `iaaa.pku.edu.cn` only) so PKU BBS issues a persistent session cookie.
- **Automatic `Set-Cookie` Writeback** — RCP response cookies from `https://bbs.pku.edu.cn` are synced back into `WebCookieManager` (including `HttpOnly` cookies) and flushed cleanly to disk.

---

## Quick Install

Because retail HarmonyOS NEXT devices require signed HAP packages locked to each developer's signing profile, we do not distribute a pre-signed `.hap` binary. You can build, auto-sign for free with a Huawei account, and install in about 5 minutes:

👉 **Read the full step-by-step guide: [docs/INSTALL.md](docs/INSTALL.md)**

Short version (Physical Phone):
1. Clone this repository or download the **`v1.0.0`** source archive from GitHub Releases.
2. Open the folder in **DevEco Studio `26.0.1`+** and enable **Automatically generate signature** (`File → Project Structure → Project → Signing Configs`).
3. Enable **USB Debugging** on your HarmonyOS phone, select it in DevEco Studio, and click **Run (`entry`)**.
4. On first launch, accept the unofficial disclaimer and tap **"IAAA 一键登录（保持登录状态）"** to sign in.

*(No phone handy? You can run it on the DevEco Studio Emulator with no Huawei account required — see [docs/INSTALL.md](docs/INSTALL.md).)*

---

## Module Structure

```text
entry/                      # HarmonyOS HAP (UI, Navigation, Service Cards, rawfile/katex)
commons/common_core/        # Shared models, errors, SafeLogger, BreakpointHelper, i18n ports
commons/common_network/     # HostAllowlist, RateLimiter, SessionCookieManager, RCP clients
commons/common_storage/     # Preferences, RDB stores (cache, favorites, drafts, offline, history), AssetStore
commons/common_ui/          # DesignTokens, GlassSurfaceHelper, UnofficialBanner
data/bbs_datasource/        # Nuxt/HTML/KaTeX dual-layer parsers, MarkdownToBbsHtml, PkuBbsRepository
```

## Project Documentation

- [docs/INSTALL.md](docs/INSTALL.md) — **Installation, signing, updating & troubleshooting guide**
- [PRD.md](PRD.md) — Product requirements, scope, user flows, and NFRs
- [ROADMAP.md](ROADMAP.md) — Iteration history (Phase 0 → `v1.0.0`) & future ideas
- [ARCHITECTURE.md](ARCHITECTURE.md) — Module layout, cookie bridge, caching, and security boundaries
- [DEVLOG.md](DEVLOG.md) — Chronological engineering log
- [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) — Native HarmonyOS tokens & surface styling
- [docs/REAL_DEVICE_QA.md](docs/REAL_DEVICE_QA.md) — Physical device QA checklist
- [docs/spikes/](docs/spikes/) — GET-only protocol verification reports

## Privacy & Ethics

- Zero plaintext password forms or credential capture.
- Zero extraction of external desktop browser cookies.
- BBS session cookies are strictly isolated to `https://bbs.pku.edu.cn`; external images and translation providers run on cookie-free `UnauthenticatedHttpClient`.
- Conservative request throttling, zero background scraping, zero ads, and zero telemetry.
- Zero automatic retries on write requests (posting, replying, editing, deleting, reporting, reprinting).

## Third-Party Licenses

- **This project:** [MIT License](LICENSE)
- **KaTeX `v0.16.21`:** MIT License — bundled offline at `entry/src/main/resources/rawfile/katex/` ([LICENSE](entry/src/main/resources/rawfile/katex/LICENSE))
