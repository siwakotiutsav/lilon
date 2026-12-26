# Installing LILON (Android, Windows, Linux & macOS)

**Official & Exclusive Download Source:** https://github.com/siwakotiutsav/lilon/releases

> **Why do Windows / macOS show a warning on first launch?**
> LILON is a **100% unpaid, zero-revenue, non-commercial community hobby project**. Eliminating Windows Defender SmartScreen and Apple Gatekeeper warnings requires paid third-party certificates (Windows OV/EV Authenticode certificates or Azure Trusted Signing, and the \$99/year Apple Developer Program). Rather than faking self-signed certificates, LILON ships clean open-source builds directly from GitHub Actions together with **`SHA256SUMS.txt`** so you can verify your download is 100% authentic.

---

## 1. Windows (x64 Installer — `setup.exe`)

1. Download **`lilon-v4.5.0-windows-x64-setup.exe`** from the GitHub Release page.
2. Double-click the installer.
3. If **Windows Defender SmartScreen** displays *"Windows protected your PC"*:
   - Click **More info**
   - Click **Run anyway**
4. Follow the Setup wizard (choose per-user install without admin rights or system-wide install). LILON adds Start Menu & Desktop shortcuts using the official LILON icon and uninstalls cleanly from **Settings → Apps → Installed apps**.
5. *Upgrading from an older version?* If Windows Explorer temporarily shows an older cached desktop shortcut icon, run `ie4uinit.exe -show` in Run (`Win + R`) to refresh the Windows icon cache immediately.

---

## 2. macOS (`.dmg` Disk Image — Apple Silicon & Intel)

1. Download **`lilon-v4.5.0-macos.dmg`** from the GitHub Release page.
2. Double-click the `.dmg` and drag **`LILON.app`** into **`Applications`**.
3. On first launch, macOS Gatekeeper may warn that the developer cannot be verified (unsigned free open-source build; ad-hoc signed so Apple Silicon M1–M4 runs cleanly):
   - **Option A (Finder):** Right-click (or Control-click) **`LILON.app`** in `Applications` → click **Open** → click **Open** in the dialog.
   - **Option B (Terminal):**
     ```bash
     xattr -dr com.apple.quarantine /Applications/LILON.app
     ```
4. After the first open, LILON launches normally every time.

---

## 3. Linux (Ubuntu / Debian x64 — `.deb` Installer)

1. Download **`lilon-v4.5.0-linux-x64.deb`** from the GitHub Release page.
2. Install via `apt` (this automatically installs GTK3, SQLite3, and GStreamer audio dependencies):
   ```bash
   sudo apt update
   sudo apt install ./lilon-v4.5.0-linux-x64.deb
   ```
3. Launch **LILON** from your Applications menu or run `lilon` in a terminal.
4. **Audio / Microphone Recording Note:** Audio playback uses GStreamer (`gstreamer1.0-plugins-base`, `gstreamer1.0-plugins-good`, installed automatically by the `.deb`). For microphone recording in **Train Voice**, ensure `pulseaudio-utils` (or `pipewire-pulse`) and `ffmpeg` are installed:
   ```bash
   sudo apt install pulseaudio-utils ffmpeg
   ```
5. To uninstall cleanly anytime:
   ```bash
   sudo apt remove lilon
   ```

---

## 4. Android (`.apk`)

1. Download **`lilon-v4.5.0-android.apk`** directly on your Android phone from GitHub Releases.
2. Tap the downloaded file and allow **Install unknown apps** for your browser/file manager if prompted.
3. Future updates can be checked manually anytime inside **Profile → App Updates** (zero tokens, directly from `siwakotiutsav/lilon`).

---

## 5. Verify Download Authenticity (`SHA256SUMS.txt`)

Every GitHub Release includes **`SHA256SUMS.txt`** generated inside GitHub Actions from the exact compiled binaries. Compare your downloaded file's SHA-256 hash before installing:

- **Windows (PowerShell):**
  ```powershell
  Get-FileHash .\lilon-v4.5.0-windows-x64-setup.exe -Algorithm SHA256
  ```
- **macOS (Terminal):**
  ```bash
  shasum -a 256 lilon-v4.5.0-macos.dmg
  ```
- **Linux (Terminal):**
  ```bash
  sha256sum -c SHA256SUMS.txt --ignore-missing
  ```
