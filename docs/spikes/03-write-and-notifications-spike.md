# Phase 2 Spike Report — M2.0, M2.0b & M2.2 Write-Path Contracts

> **Status:** PASS — Complete write-path, CSRF, favorite toggle, and attachment upload contracts verified from public Nuxt JS bundles (`D9V0vtgD.js`, `Bio7zReh.js`, `CfgcJJPS.js`, `CarYcOkm.js`) with **user approval**  
> **Date:** 2026-12-26  
> **Method:** Strictly **GET-only** inspection — zero POST/PUT/DELETE/PATCH requests sent autonomously  
> **Privacy Rule:** Zero cookie values, CSRF token values, usernames, UIDs, student IDs, or private mail/post text recorded.

---

## 1. Verified Auth / CSRF Contract

- **CSRF Token Source:** Embedded in SSR `__NUXT_DATA__` under the `csrf` key (kept strictly in memory in `BbsHttpClient`; never written to disk or logged).
- **CSRF Request Header:** **`x-csrf-token`** (verified in `/_nuxt/zGgh0EIK.js`: `headers.set('x-csrf-token', state.csrf)`).
- **Unauthenticated / Expired Status:** API requests return HTTP **`401`** (HTML pages redirect to `/login` with HTTP `200`).

---

## 2. Verified `PostForm` Write Schemas (`CfgcJJPS.js` + `CarYcOkm.js`)

| Action | Method & Endpoint | Exact JSON Body Fields |
| :--- | :--- | :--- |
| **Create New Thread** | `POST /api/boards/<boardSlug>/topics` | `{ title, html, mediaIds: [], keepAttachmentIds: [], signature: "none", notifyReplies, anonymous, noReply, submissionKey }` |
| **Reply to Topic / Floor** | `POST /api/topics/<topicId>/replies` | `{ title, html, parentPostId?, mediaIds: [], keepAttachmentIds: [], signature: "none", notifyReplies, anonymous, submissionKey }` |
| **Get Post Edit Seed** | `GET /api/content/posts/<postId>` | Returns raw TipTap source `{ title, html, editStamp, attachments }` (verified from `Vyo4499E.js`) |
| **Edit Post (Revision)** | `POST /api/posts/<postId>/revisions` | `{ title, html, mediaIds, keepAttachmentIds, editStamp, signature, submissionKey }` |
| **Delete Post** | `POST /api/posts/<postId>/delete` | `{ note }` (verified from `DvSSvBPe.js` `BbsPostActions`) |
| **Open Notification** | `POST /api/notifications/<id>/open` | `{}` → Response: `{ target }` (verified from `Bmo1KosI.js`) |
| **Toggle Board Favorite** | `POST /api/boards/<boardSlug>/favorite` | `{ action: "add" \| "remove" }` |
| **Upload Attachment / Image** | `POST /api/attachments` | `FormData`: `target` (JSON string), `uploadKey`, `file` (max **`20 MB`**, max side **`4096 px`**) |

### Validation & Formatting Rules (`CarYcOkm.js`)
- **`titleMax`:** **`48`** weighted units (`codePoint > 255` counts as `2`, else `1` → max **24 Chinese characters** or **48 ASCII characters**).
- **`bodyMax`:** **`40,000`** characters; **`htmlMax`:** `1,048,576` bytes.
- **Reply Title Prefix:** `startsWith('Re: ') ? title : 'Re: ' + title`.
- **Idempotency Key (`submissionKey`):** 32-char lowercase hex string from 16 cryptographically random bytes (generated via `@kit.CryptoArchitectureKit`, reused across draft saves for the same post).
- **Response Location:** Server returns JSON containing `location` (e.g., `/topics/<num>` or `/posts/<num>`).
- **Pre-flight Read Endpoints:** `GET /api/content/boards/<slug>` (`anonymous`, `section`, `slug`), `GET /api/posts/<id>` (`post.canReply`, `access.anonymous`, `replyQuote`).
- **Auto-Retry Rule:** **0 automatic retries on POST** to prevent duplicate posts.

---

## 3. Verified Read-Only P1 Contracts (Live on Emulator)

| Feature | Route | Status |
| :--- | :--- | :--- |
| **Account Profile** | `/home` (reuses startup HTML) & `/profile` | **M2.1 Wired & Verified** |
| **Server Favorites** | `GET /favorites` | **M2.3 Wired & Verified** (`count=6 unread=6`) |
| **Notifications** | `GET /notifications` (`?filter=<val>`) | **M2.3 Wired & Verified** |
| **Full Board Directory** | `GET /boards` + `GET /boards?section=<val>` | **214/214** boards across 6 zones, 100% Chinese names |
| **Board Feed Modes** | Continuous Scroll (`连续流`) / Paged (`分页`) + Time (`按时间`) / Hot (`按热度`) | **Implemented & Verified** |

---

## 4. Verified Floor-Action Endpoints (`DvSSvBPe.js`, `BEwz2RZe.js`, `DiNdhBwt.js`, `B_1BWyBz.js`)

Inspected strictly via **GET-only** requests on public frontend Nuxt chunks (zero live POST requests sent autonomously):

| Action | Method & Endpoint | Exact JSON Body / Response Fields |
| :--- | :--- | :--- |
| **Like / Dislike / Clear** | `POST /api/posts/<postId>/reaction` | Body: `{ value: "like" \| "dislike" \| "none" }` → Response: `{ likes, dislikes, reaction }` |
| **List Report Categories** | `GET /api/reports/categories` | Response: `Array<{ key, label }>` |
| **Submit Report** | `POST /api/reports` | Body: `{ type: "post", objectId, category, note }` → Response: `{ repeated?: boolean }` |
| **Reprint Post** | `POST /api/posts/<postId>/reprint` | Body: `{ board, submissionKey }` → Response: `{ location }` |
| **List Corpus Directories** | `GET /api/corpus/nodes` | Response: `{ directories: Array<{ id, path }> }` (may return `no_corpus` error code when user has no corpus) |
| **Add Post to Corpus** | `POST /api/corpus/nodes` | Body: `{ kind: "text", title, parentId, sourcePostId, submissionKey }` |

### Verified `ReadingQuote` & Reaction Fields (`B_1BWyBz.js` + `DvSSvBPe.js`)
- `post.quote`: `{ postId, author, lines: string[], html?, notice? }` (renders `"${author} 在 ta 的帖子中提到："` header separately from post body).
- `post.reaction`: `'like' | 'dislike' | 'none'`; `post.canReact`: `boolean`; `post.showReactions`: `boolean`.

---

## 5. Verified Rich TipTap HTML & Media Attachment Contracts (`CfgcJJPS.js`, `B_1BWyBz.js`, `DBbhaki0.js`, `BJSEZng8.js`, `ixsnlR9I.js`)

Inspected strictly via **GET-only** requests on public frontend Nuxt bundles (2026-12-28):

- **Color Palette (16 colors — ANSI primary + bright):**
  - Primary: `#000000`, `#c00000`, `#00c000`, `#c0c000`, `#0000c0`, `#c000c0`, `#00c0c0`, `#c0c0c0`
  - Bright: `#404040`, `#ff4040`, `#40ff40`, `#ffff40`, `#4040ff`, `#ff40ff`, `#40ffff`, `#fefefe`
- **Verified TipTap HTML Serialization:**
  - Inline styles: `<strong>`, `<em>`, `<u>`, `<s>`, `<code>`, `<span style="color: #RRGGBB">`, `<span style="background-color: #RRGGBB">`, `<a href="...">` (`https?://` or `/`)
  - Blocks: `<blockquote><p>...</p></blockquote>`, `<pre><code class="language-...">...</code></pre>` (lang `/^[a-zA-Z0-9_+-]{1,30}$/`), `<p><br></p>`
  - Math/LaTeX (`El.renderHTML`): inline `<code data-math="math">...</code>`, display `<p><code data-math="tex">...</code></p>`
  - Inline images: `<img src="..." alt="...">` restricted to `/^\/media\/(?:attachments\/[1-9]\d*|uploads\/[1-9]\d*|highlights\/[1-9]\d*\/[1-9]\d*)$/`
- **Attachment Upload & Cleanup:**
  - Upload: `POST /api/attachments` (`FormData`: `target` JSON string `{ kind: 'topic', boardSlug }` or `{ kind: 'reply', topicId }`, `uploadKey`, `file`), allowed MIME: `image/png`, `image/jpeg`, `image/gif`; limits: `20` attachments/post, `20 MB` (`20971520` bytes), max side `4096 px`.
  - Delete temp upload: `DELETE /api/attachments/uploads/<id>`.
  - Submit links temporary uploads via `mediaIds: number[]` in `PostForm`.

## 6. Remaining Optional Future Items
- Post revision/edit UI (`POST /api/posts/<postId>/revisions`).
- Live publish & attachment upload test on a designated test board (performed manually by the user).
