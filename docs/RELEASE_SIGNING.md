# Persistent Android Release Signing (Seamless In-Place APK Updates)

By default on GitHub Actions, an unsigned Flutter release falls back to an **ephemeral debug key** that changes on every CI runner — which forces Android users to uninstall the old APK (losing local SQLite progress unless backed up) before installing a new release.

Setting up **one permanent release keystore** once (5 minutes, 100% free) gives every future LILON APK the exact same cryptographic signature so users can tap **Update** in-place while preserving 100% of their streaks, XP, and downloaded language packs.

---

## Step 1: Generate a Permanent Keystore (One-Time, Local Machine)

Run this command once locally (requires Java JDK `keytool`):

```bash
keytool -genkeypair -v \
  -keystore lilon-release.jks \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -alias lilon_release
```

Choose a strong keystore password and key password, and **back up `lilon-release.jks` privately in a password manager**. **NEVER commit `.jks` or `key.properties` to Git** (both are already in `.gitignore`).

---

## Step 2: Base64-Encode the Keystore File

- **Windows (PowerShell):**
  ```powershell
  [Convert]::ToBase64String([IO.File]::ReadAllBytes("lilon-release.jks")) | Set-Clipboard
  ```
- **macOS / Linux:**
  ```bash
  base64 -w 0 lilon-release.jks   # Linux
  base64 -i lilon-release.jks     # macOS
  ```

---

## Step 3: Add the 4 GitHub Repository Secrets

Go to **GitHub → `siwakotiutsav/lilon` → Settings → Secrets and variables → Actions → New repository secret** and add:

| Secret Name | Value |
| :--- | :--- |
| `ANDROID_KEYSTORE_BASE64` | Base64 output from Step 2 |
| `ANDROID_KEYSTORE_PASSWORD` | Your keystore password |
| `ANDROID_KEY_ALIAS` | `lilon_release` |
| `ANDROID_KEY_PASSWORD` | Your key password |

---

## Step 4: Verify Next CI Build

On the next push to `main`:
1. `.github/workflows/build-apk.yml` automatically decodes `lilon-release.jks`, generates a transient `android/key.properties`, signs `app-release.apk`, and deletes the temporary keystore files before the job exits.
2. `pubspec.yaml` increments the build number (`version: 4.3.0+20`, `+21`, ...) so Gradle's `versionCode = flutter.versionCode` always increases monotonically.
3. Users installing the first keystore-signed release will do one final clean install (after exporting a JSON backup in **Profile → Backup**), and **every future update after that installs cleanly in-place with zero uninstall required**.
