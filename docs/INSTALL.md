# Installation Guide — PKUBBS for HarmonyOS (Unofficial)

> **Why isn't there a ready-to-install `.hap` file attached to the release?**  
> Retail HarmonyOS NEXT smartphones only install `.hap` packages signed with a profile bound to your device UDID. Huawei provides **free Automatic Signing** inside DevEco Studio using any regular Huawei account — building and installing locally takes about **5 minutes** and gives you full control over what runs on your phone.

---

## Prerequisites

- **PC:** Windows 10/11 or macOS with **[DevEco Studio `26.0.1` or later](https://developer.huawei.com/consumer/cn/deveco-studio/)** (includes the HarmonyOS SDK, Hvigor, `jbr`, and `hdc`).
- **Device (choose one):**
  - A **HarmonyOS `6.0+` / `7.0+` smartphone/tablet** + USB data cable, **or**
  - A **DevEco Studio Emulator** (no Huawei account needed!).
- **Account:** A Peking University BBS account (PKU IAAA login).

---

## Method 1: Install on a Physical Phone via DevEco Studio (Recommended)

### 1. Download the Source Code
Clone the repository or download the **`v1.0.0`** source zip from GitHub Releases and extract it to a simple path (avoid spaces or special characters if possible):

```bash
git clone https://github.com/vdmont/pkubbs-harmony-unofficial.git
cd pkubbs-harmony-unofficial
```

### 2. Open & Sync in DevEco Studio
1. Launch **DevEco Studio**.
2. Click **Open** and select the `pkubbs-harmony-unofficial` folder.
3. Wait for project indexing and `ohpm` dependency sync to complete (bottom status bar).

### 3. Enable Developer Mode & USB Debugging on Your Phone
1. Open **Settings → About phone** (`设置 → 关于手机`).
2. Tap **Build number** (`版本号`) **7 times** until Developer Options are enabled.
3. Go to **Settings → System → Developer options** (`设置 → 系统和更新 → 开发人员选项`).
4. Turn on **USB debugging** (`USB 调试`).
5. Connect your phone to your PC via USB. When prompted:
   - Choose **File Transfer** (`传输文件`) mode if asked.
   - Unlock the screen and tap **Allow / Always allow** (`允许 / 始终允许`) on the USB debugging trust dialog.

### 4. Configure Free Automatic Signing
> **Privacy & Git Note:** `.gitignore` already excludes `.sign/`, `*.p12`, `*.cer`, `*.p7b`, and `*.csr` so your signing keys are never committed.

1. In DevEco Studio, open **File → Project Structure → Project → Signing Configs**.
2. Check **Automatically generate signature** (`自动签名`) and sign in with your Huawei Developer account when prompted.
3. Wait until DevEco Studio generates the debug signing profile for `io.github.vdmont.pkubbs_unofficial`.
   - *Tip:* If Huawei reports that the bundle name is already claimed on another account, open `AppScope/app.json5` and change `"bundleName"` to your own reverse-domain ID (for example `io.github.<yourname>.pkubbs_unofficial`), then retry Automatic Signing.
4. Click **Apply → OK**.

### 5. Build & Install
1. Select your physical phone in the device dropdown at the top of DevEco Studio.
2. Click the green **Run (`entry`)** button (▶).
3. DevEco Studio will compile, sign, and install **未名阅读 (非官方)** on your phone automatically.

---

## Method 2: Command-Line Build & Update (`hvigorw` + `hdc`)

Once Automatic Signing is configured once in DevEco Studio (Method 1, Step 4), you can rebuild and update directly from PowerShell without losing your login cookies, favorites, or offline cache:

```powershell
# Point to DevEco Studio's bundled Java runtime and SDK
$env:JAVA_HOME = 'C:\Program Files\Huawei\DevEco Studio\jbr'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
$env:DEVECO_SDK_HOME = 'C:\Program Files\Huawei\DevEco Studio\sdk'

# Build the signed debug HAP
& 'C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' assembleHap --mode module -p product=default -p buildMode=debug --no-daemon

# Confirm your phone is connected and authorized
& 'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' list targets

# Install in-place (-r preserves cookies, favorites, drafts, and offline cache)
& 'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r 'entry\build\default\outputs\default\entry-default-signed.hap'
```

*(If multiple devices/emulators are connected, pass `-t <deviceSerial>` before `install -r`.)*

---

## Method 3: Run on DevEco Studio Emulator (No Signing Required)

1. Open the project in **DevEco Studio `26.0.1`+**.
2. Open **Tools → Device Manager** and start a HarmonyOS Phone (e.g., `Mate 90 Pro`) or Foldable (`Mate X8`) emulator.
3. Select the emulator in the device dropdown and click **Run (`entry`)**.

---

## First Launch & Staying Signed In

1. Accept the **Unofficial Client Disclaimer** (this client is independent and not affiliated with PKU or PKU BBS).
2. On the login page, tap **"IAAA 一键登录（保持登录状态）"** (or manually tick **下次自动登录** on the BBS web page before tapping IAAA login).
   - *Why:* PKU BBS's web login page leaves "Auto-login" unchecked by default, which causes sessions to expire after ~3–6 hours. The shortcut sends you through `https://bbs.pku.edu.cn/auth/iaaa?remember=1` so the server issues a long-lived persistent session cookie, and the app automatically syncs server `Set-Cookie` renewals back to disk.
3. *(Optional)* Add the **Top Ten Service Card (`2×4` or `4×4`)** from your phone's home-screen widget picker after signing in.
4. *(Optional)* Enable UI language (`中文` / `English` / `한국어` / `日本語`) and free/BYO-key translation in **Settings**.

---

## Troubleshooting

| Symptom | Fix |
| :--- | :--- |
| **`hdc list targets` shows `Unauthorized`** | Keep **DevEco Studio open** (it runs the persistent `hdc` daemon needed for HarmonyOS USB handshakes). Unlock your phone, switch USB mode to **File Transfer (`传输文件`)**, or tap **Revoke USB debugging authorizations (`撤销 USB 调试授权`)**, toggle USB debugging off/on, and replug the cable. |
| **`spawn java ENOENT` during CLI build** | Set `$env:JAVA_HOME = 'C:\Program Files\Huawei\DevEco Studio\jbr'` and prepend `$env:JAVA_HOME\bin` to `$env:PATH` (see Method 2). |
| **Bundle name already registered during signing** | Change `"bundleName"` in `AppScope/app.json5` to your own unique reverse-domain identifier and re-run **Automatically generate signature**. |
| **Emulator shows visual tearing/triangles** | Some Windows GPUs trigger tearing in the HarmonyOS emulator with live blur; this does **not** occur on physical Vulkan HarmonyOS phones. |
| **Login expires after a few hours** | Sign out once in **Settings** and sign back in using **"IAAA 一键登录（保持登录状态）"** on the login page. |
| **Want to update without losing data** | Always run `hdc install -r ...` (replace mode) or click **Run** in DevEco Studio — never uninstall first unless you want a clean wipe. |

---

## Need More Details?
- [README.md](../README.md) — Feature overview & privacy guarantees
- [docs/REAL_DEVICE_QA.md](REAL_DEVICE_QA.md) — Full physical-device QA checklist
- [ARCHITECTURE.md](../ARCHITECTURE.md) — Technical architecture & security boundaries
