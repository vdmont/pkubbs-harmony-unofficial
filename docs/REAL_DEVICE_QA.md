# Physical HarmonyOS Device QA & Signing Runbook (`v1.0.0-mvp`)

> **Goal:** Verify the completed Phase 1 Read-Only MVP (`io.github.vdmont.pkubbs_unofficial`) on a real HarmonyOS `6.0.0(20)`+ smartphone (with Vulkan GPU and real Wi-Fi / 5G network conditions).

---

## 1. Connect Your Phone & Verify `hdc`

1. On your HarmonyOS phone: **Settings → About phone** → tap Build Number 7 times to enable **Developer options**.
2. Go to **Settings → System → Developer options** → enable **USB debugging**.
3. Connect the phone to your PC via USB and confirm the trust prompt on screen.
4. Verify detection in terminal:
   ```powershell
   & 'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' list targets
   ```
   You should see your phone's serial ID (not just `127.0.0.1:5555`).

---

## 2. Configure Automatic Signing (DevEco Studio `26.0.1`)

> **Security Note:** `.gitignore` already excludes `*.p12`, `*.cer`, `*.p7b`, `*.csr`, and `signing/`. Never commit signing keys or profiles to Git.

1. Open `PKUBBS-harmony` in **DevEco Studio `26.0.1`**.
2. Go to **File → Project Structure → Project → Signing Configs**.
3. Check **Automatically generate signature** and sign in with your Huawei Developer account when prompted.
4. Wait for DevEco Studio to populate the debug signing config for `io.github.vdmont.pkubbs_unofficial`.
5. Click **Apply → OK**.

---

## 3. Build & Install on Physical Phone

- **In DevEco Studio:** Select your physical phone in the top device dropdown and click **Run (`entry`)**.
- **Or via CLI (once signing is configured in DevEco Studio):**
  ```powershell
  # Build signed debug HAP
  & 'C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' assembleHap --mode module -p product=default -p buildMode=debug --no-daemon

  # Install (preserving app data)
  & 'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r entry\build\default\outputs\default\entry-default-signed.hap
  ```

---

## 4. Real-Device QA Checklist

Record pass/fail and observations in `DEVLOG.md` (zero cookies, tokens, student IDs, or private post text!):

- [ ] **First Launch & Auth:** Unofficial Disclaimer gate → PKU IAAA WebView login → lands on live **今日十大** (`topTen=10 hotBoards=10`).
- [ ] **Cold-Start Persistence:** Force-close app and relaunch → stays signed in and loads `/home` via single startup prefetch (`[DATA] Home seeded from startup verify`).
- [ ] **Network Latency vs. Emulator:** Open `hdc shell hilog -x -T PKUBBS` and compare `[HTTP] GET ... ms=... enc=...` and `[IMG] GET ... ms=... bytes=...` on real Wi-Fi / 5G vs. Emulator NAT (~`0.8–2.4 s` warm/cold).
- [ ] **Image Loading & Lightbox:** Open an image-heavy thread (e.g., `/topics/6335098693726`), verify avatars + downsampled photos load smoothly, tap to zoom in lightbox, and back out mid-load to confirm `cancelPendingImages()` keeps navigation fast.
- [ ] **Reply Threading Pill & Tree Layout:** Toggle **全部楼层 / 只看楼主** and **按时间 / 楼层树** — verify white active pill highlight tracks accurately, animation feels smooth, nested count hint updates, and Tree mode hides redundant `回复 N楼` labels.
- [ ] **Search & Web Fallback:** Test all 3 Search tabs (**搜版面**, **已读与收藏**, **站内网页搜索**) and the top-bar link button (**在网页中打开原帖**). Check if `hilog` prints `[M02-SEARCH] route=...` when searching online.
- [ ] **Local Favorites & Offline Mode:** Star a board & thread, switch to **收藏**, turn on Airplane Mode, confirm cached threads and favorites open cleanly offline.
- [ ] **Theme, Font Scale & Image Policy:** Verify **跟随系统 / 浅色 / 深色**, **小 / 标准 / 大 / 超大** font scales, and **始终自动 / 仅 Wi-Fi / 手动点按** image load policy without clipping.
- [ ] **GPU / Visual Rendering Check (Vulkan):** Confirm zero tearing/triangles/scanlines anywhere. *(Once confirmed, we can optionally evaluate restoring subtle native `BlurStyle.COMPONENT_THICK` on the bottom `Tabs` bar and/or `HdsNavigation` scroll blur for physical Vulkan devices!)*
- [ ] **Clean Logout:** **设置 → 退出登录并清空 Cookie** wipes cookies and read/image caches while preserving local Favorites.
