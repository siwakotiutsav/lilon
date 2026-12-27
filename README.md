# LILON — Learn Indigenous Languages of Nepal 🇳🇵

**"Speak Your Roots."**

**Official & Exclusive Distribution:** https://github.com/siwakotiutsav/lilon

LILON (*working brand name pending final trademark clearance*) is a **noncommercial, offline-first multilingual language-learning platform** (Android, Windows, Linux, macOS) built on our verified Spanish learning engine and expanded to preserve and teach Nepal's indigenous and regional languages.

> ### Strict GitHub-Only, Non-Commercial & Voluntary Community Policy
> - **Strictly GitHub-Only Distribution:** LILON is published **exclusively on GitHub** (`siwakotiutsav/lilon`). It is **not** published on Google Play, the Apple App Store, F-Droid, or any third-party app store.
> - **No Redistribution / Re-Uploading to App Stores:** Nobody is permitted to download, repackage, mirror, or upload LILON binaries, source code, or community language packs to Google Play, the Apple App Store, or any other free or paid app store/marketplace without explicit written permission from the maintainer. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
> - **100% Unpaid, Freewill, Voluntary Community Collaboration:** LILON is a strictly **noncommercial, zero-revenue, hobby/educational project**. There are no ads, no subscriptions, no paid tiers, no sponsorships, no donations, and no compensation of any kind. Every contributor participates voluntarily out of free will for language preservation and learning.
> - **Zero AI Voice Training:** Community-contributed human voice recordings are played directly for human learners and are **never** used for AI/TTS model training or voice cloning.

> **Licensing & Scholarly Transparency:** Every vocabulary item, lesson, and exercise in LILON's downloadable Nepal language packs is traceable to openly licensed linguistic corpora (`CC-BY-4.0`, `CC-BY-SA-4.0`, `CC-BY-2.0 FR`) or explicitly tagged as `DRAFT_NEEDS_REVIEW` / `COMMUNITY_CREATED`. Automated validation checks structure, Unicode, distractor safety, and attribution — **it is NOT native-speaker verification**.

---

## Default Community Voice, Lesson Voice Download Prompt & Seamless TTS Fallback (v4.5.5)
- **Community Voice (Best / Highest-Rated) Default Everywhere:** Every learner now defaults to the highest-rated verified/community human voice across Lessons, Quizzes, Flashcards, Dictionary, Guidebook, Hints, and Practice with zero manual setup, while explicit Settings overrides (Device TTS or Preferred Contributor) persist across app restarts.
- **Non-Blocking Lesson Voice Download Prompt:** Opening a lesson checks strictly the **active learning language** (e.g., Nepali never fetches Maithili/other languages) and shows a compact, non-blocking banner (*"Community voices are available for this lesson (X clips). Download now for real human pronunciation?"*) with **Download Now** (compact progress bar + `RIFF`/`WAVE` & `sha256` verification + instant in-place playback refresh without restarting the lesson) and **Not Now / Use Fallback**.
- **Clean Automatic Fallback Chain (Zero Hiss / Zero Silence):** Strictly routes `Verified Community .wav (playVerifiedLocalWav) → Bundled offline WAV (exact language, validated PCM) → Android / Device / Platform TTS (exact language only, or sherpa-onnx) → Clear honest notice`. Missing, corrupt, or failed community WAV files are never played and fall through immediately.

## Unified Raw `audioplayers` Playback (Lessons = Preview), Full-Clip Completion & Android AudioContext Fix (v4.5.4)
- **One Exact Playback Path Everywhere (`AudioPlaybackEngine.playVerifiedLocalWav`):** Unified Preview / Voice Cache Inspector, Lessons, Quizzes, Flashcards, and Dictionary onto a single `audioplayers` helper passing the unmodified, full-length downloaded `.wav` via `DeviceFileSource(localPath)` with `ReleaseMode.stop` and `volume: 1.0` (removed the separate Windows `PlaySoundW` branch and fixed `AppState.speakTargetText` / `refreshCommunityCatalog` to always hydrate cached `.wav` files from disk before lookup so Lessons always resolve the exact same cached files as Preview).
- **Zero End-of-Clip Truncation & Android Audio Fix:** Configured Android `AudioContext` (`AndroidContentType.speech` + `AndroidUsageType.media` + `AndroidAudioFocus.gainTransientMayDuck`), tracked natural playback completion via `onPlayerComplete` without redundant `stop()` calls or premature timers, and routed Quiz audio prompt buttons with explicit `wordId`.
- **One-Line Playback Diagnostic Log:** Every Play logs `LILON AudioPlay | source=lesson|preview vocab_id=... local_path=... byte_size=... duration_ms=... player_error=...`.

## Native Windows WAV Fix, Voice Cache Audition Inspector, Strict Per-Language Sync & On-Demand Lesson Audio (v4.5.3)
- **Fixed Silent / Fraction-Second Community `.wav` Playback (`WindowsNativeWavPlayer`, `DeviceAudioPlayerBackend`, `WavAudioInspector`):**
  - On Windows (`1.0x` `.wav` clips), plays unmodified PCM `.wav` files directly through native `winmm.dll` (`PlaySoundW`), completely bypassing `audioplayers_windows` / Windows MediaFoundation `IMFMediaEngine` silent-click & `seek(0)` stall bugs.
  - Across Android, macOS, Linux, and variable-speed desktop playback, removed the stalling `seek(Duration.zero)` call after `setSource`, enforced `ReleaseMode.stop` and `volume: 1.0`, stopped TTS without double-stopping `AudioPlayer`, and attached `onPlayerStateChanged` / `onPlayerComplete` / `onLog` plus full pre-playback `RIFF`/`WAVE` header diagnostics (`vocab_id`, path, size, first 12 bytes, sample rate, channels, bits-per-sample, duration).
- **Voice Cache & Audition Inspector (`VoiceUpdatesPanel`):** Added a **"Browse / Test Downloaded Voices"** section inside **Voice Packs & Updates** listing every cached `.wav` clip strictly for the active learning language (`vocab_id`, word text, contributor, KB size, sample rate, duration) with a direct **Play** button and clear status/error readout.
- **Strictly Isolated Per-Language Voice Downloads & On-Demand Lesson Audio:** Syncing voices (`Check & Update Voices`, daily ETag sync, and automatic on-demand check when opening a lesson) strictly filters and caches clips **only for the active learning language** — studying Nepali never downloads Maithili, Tamang, Tharu, or Nepal Bhasa clips.
- **Strict Automatic Community Voice Priority:** Automatically defaults to the highest-rated verified/community human recording (fetching on demand if listed in the active language manifest before falling back to bundled offline WAV → exact-language Device TTS → honest unavailable notice).

## Unmodified Full-Length Raw `.wav` Playback, Train Voice Auto-Stop VAD & CI Hardening (v4.5.1)
- **Raw Full-Length Community `.wav` Playback (`WavAudioInspector`, `AudioPlaybackEngine`):** Removed custom Dart `16 kHz -> 44.1 kHz` PCM resampling and trailing silence padding. `WavAudioInspector` is now strictly read-only (`RIFF`/`WAVE` & `sha256` validation + pre-playback diagnostics), and every OS audio stack (Windows MediaFoundation/WASAPI, Android AudioTrack, macOS AVFoundation, Linux GStreamer) decodes the exact unmodified cached `.wav` file natively.
- **Koshira-Style Auto-Stop on Silence in `Train Voice` (`TrainVoiceAutoStopController`):** Waits for speech onset first (never cuts off natural leading pauses), automatically stops recording after ~1.7s of continuous silence, enforces an 11s hard safety cap, and includes a clean **`Auto-stop on silence`** toggle (default ON) for noisy rooms.
- **CI Build Hardening (`.github/workflows/build-apk.yml`):** Added Gradle caching and automatic 3-attempt retry backoff on Android APK builds to eliminate transient Maven Central `429 Too Many Requests` failures.

## Full-Duration Community Audio Fix, Win32 LILON Icons, PC-First Desktop UI & Best Human Voice Default (v4.5.0)
- **Full-Duration Community `.wav` Playback Fix (`WavAudioInspector`, `AudioPlaybackEngine`, `CommunityCatalogService`):** Validates `RIFF`/`WAVE` headers, PCM format, sample rate, channels, bits-per-sample, duration, and SHA-256 right before playback (auto-repairing/re-downloading corrupt cached clips), sets `ReleaseMode.stop` so `audioplayers_windows` never tears down `IMFMediaSource` mid-buffer, and cleanly resamples low-rate (`16 kHz`) community WAVs to `44.1 kHz` with 350ms trailing silence padding so Windows MediaFoundation/WASAPI never clips utterances after ~1 second or produces resampler hiss.
- **Official LILON Windows Icon Across Shortcut, Taskbar, Titlebar & Installer:** Regenerated `windows/runner/resources/app_icon.ico` using classic uncompressed 32-bit BGRA DIB frames (`16, 24, 32, 48, 64, 128px`) + `256px` HiDPI PNG, wired `WM_SETICON` (`ICON_BIG` & `ICON_SMALL`) in `windows/runner/win32_window.cpp`, and updated `installers/windows/lilon_setup.iss` to explicitly bind `lilon_app_icon.ico` to Start Menu, Desktop shortcuts, installer wizard, and Add/Remove Programs.
- **Major PC-First Desktop UI Redesign (`>= 900px`):** Introduces a fixed left sidebar (`248px`) + **Desktop Top Utility Bar** (breadcrumbs, quick Dictionary search, interactive **Voice Source pill**, compact streak/XP/goal chips), a **2-column Desktop Unit Dashboard Grid** in Learn, a **3-column Practice Hub**, split **master-detail Dictionary**, compact non-stretched action buttons, and full keyboard shortcuts (`Space`/`R`, `1–4`, `Enter`, `Esc`). Android tablets (`600–899px`) continue using the compact `NavigationRail` + 2-column grids.
- **Automatic Best Community Voice Default + Dismissible Switch Voice Banner:** Automatically defaults to the highest-rated verified/community human voice across lessons, quizzes, flashcards, and dictionary (with zero setup and text-fallback matching), plus a dismissible **Community Voices Available** banner (`CommunityVoiceBanner`) with a one-tap **Switch Voice** selector (`showQuickVoiceSwitcherSheet`).

## Desktop Crash Fixes, Adaptive Desktop/Tablet UI, Official LILON Branding & Voice Pack Panel (v4.4.0)
- **Desktop Audio Hang & Crash Fixes (`AudioPlaybackEngine`, `AudioService`, `main.dart`):** Replaced blocking desktop TTS/audio calls with a serialized, generation-guarded async playback queue, fixed Windows MediaFoundation `setPlaybackRate` ordering and SAPI UI-thread deadlocks, validated WAV files before playback, and added global `FlutterError.onError` / `PlatformDispatcher.instance.onError` crash guards.
- **True Adaptive Desktop & Tablet UI (`HomeShell`, `ResponsiveLayout`, `DictionaryScreen`, `PracticeScreen`, `LessonScreen`):**
  - **Mobile (`< 600 px`):** Clean bottom `NavigationBar`.
  - **Tablet (`600–1024 px`, including Android tablets):** Compact `NavigationRail` + 2-column content grids.
  - **Desktop (`> 1024 px` — Windows, macOS, Linux):** Persistent left sidebar with LILON logo, active language switcher, hover-reactive navigation, and **Voice Updates** status badge + constrained centered workspace (`maxWidth: 1180`), master-detail Vocabulary view, and lesson keyboard shortcuts (`Space` / `R` play sound, `1–4` multiple-choice options, `Enter` check/continue).
- **Official LILON Branding & Icons Everywhere:** Regenerated multi-size Windows `app_icon.ico` (16–256px) and `Runner.rc` metadata, regenerated all 7 macOS `AppIcon.appiconset` PNGs (16–1024px) and `Info.plist`, and cleaned leftover `"Spanish Lingo"` UI/metadata strings.
- **Voice Scanning, Deduplication, Voice Packs Panel & Inline Rating:** Deduplicates overlapping releases (e.g. `audio-nepali-v1.0.2` vs `audio-nepali-v1.0.1-1841`) while tagging every clip with `language`, `vocab_id`, `contributor`, `release_tag`, `sha256`, and normalized status (`verified` / `needs_review` / `community`); adds a dedicated **Voice Packs & Updates** panel (`VoiceUpdatesPanel`) with installed vs. available clip counts, last checked timestamp, daily toggle, and live progress bar; and adds inline 👍/👎 + **"Suggest Correction / Re-record"** next to play buttons in Lessons, Dictionary, and Flashcards.

## Render 502/Multithreading Fix, Voice Update Toggle, Platform-Aware Updates & Android In-Place Signing (v4.3.0)
- **Render Backend Multithreading & 502 Fix ([`community_submission_backend/server.py`](community_submission_backend/server.py)):** Upgraded from single-threaded `HTTPServer` to `ThreadingHTTPServer` so `/api/v1/health` always responds immediately during WAV validation and GitHub uploads, added redacted upstream GitHub error diagnostics (`stderr`, `flush=True`) + safe descriptive JSON 502 messages, and freed base64/WAV buffers promptly for Render Free Tier's 512 MB RAM budget.
- **Manual `"Update Voices"` + Optional Daily Auto-Check Toggle:** Added `"Auto-check for new voices daily"` (OFF by default — zero background downloads when off; lightweight 24h ETag check when on) and a one-tap `"Update Voices"` button in **Profile → Voice Settings** and **Train Voice** that incrementally fetches new SHA-256-verified clips with zero app restart needed.
- **Platform-Aware App Update Downloads (`UpdateService`):** Strictly matches each OS to its native installer (Windows → `.exe`, macOS → `.dmg`, Linux → `.deb`, Android → `.apk`) and never falls back to `.apk` on desktop.
- **Persistent Android Release Signing Ready:** Configured Gradle (`android/app/build.gradle.kts`) and GitHub Actions (`ANDROID_KEYSTORE_*` secrets + monotonic `versionCode`, `4.3.0+20`) with one-time setup instructions in [`docs/RELEASE_SIGNING.md`](docs/RELEASE_SIGNING.md) so future Android updates install in-place without uninstalling.

## Live Render Backend, Installer Trust/Fixes & Verified Full Nepali Catalogue (v4.2.0)
- **Live Render Backend Wired by Default (`https://lilon-submission-backend.onrender.com`):** Flutter contribution flows (`Train Voice`, `Contributor Studio`, `Community Course Builder`) now connect directly to the live Render backend out of the box (overridable via `--dart-define=LILON_BACKEND_URL=...`), with **90-second cold-start wake-up timeouts**, a live *"Waking up community server (may take up to 60s)..."* status notice, and a 1-tap server health check.
- **Cross-Platform Installers, Optional Paid-Cert Signing, Linux Fixes & `INSTALL.md`:**
  - **Windows (`setup.exe`):** Full publisher/version metadata + optional Authenticode signing gated on paid cert secrets (`WINDOWS_CERT_PFX_BASE64`, `WINDOWS_CERT_PASSWORD`; never fakes self-signed certs).
  - **macOS (`.dmg`):** Optional Developer ID signing + Apple `notarytool` stapling gated on secrets, with honest ad-hoc signing (`codesign --force --deep --sign -`) and automated DMG mount verification so Apple Silicon M1–M4 launches cleanly.
  - **Linux (`.deb`):** Complete GTK3, SQLite3, GStreamer (`plugins-base`/`plugins-good`), and `LD_LIBRARY_PATH` wrapper verified via live `apt-get install` and `ldd` checks in CI.
  - **Authenticity & Honest Install Guide:** Every release publishes **`SHA256SUMS.txt`**, and [`INSTALL.md`](INSTALL.md) documents clear install steps (Windows *More info → Run anyway*, macOS *Right-click → Open* / `xattr`, Linux `sudo apt install`, and SHA-256 verification).
- **Verified Complete Nepali (`ne-NP`) A1–C1 Catalogue:** Exhaustively verified against all 5 CEFR sections, 27 canonical units, 116 canonical lessons, and 270 canonical `vocab_id`s (preserving all 16 verified Foundations entries & 32 bundled WAV clips untouched; newly added entries honestly tagged `DRAFT_NEEDS_REVIEW` / `origin: "community_draft"`).

## Non-Commercial Policy, Full Nepali A1–C1 Curriculum Expansion & Nepal-Inspired UI Polish (v4.1.0)
- **Strict GitHub-Only Policy (`LICENSE`, `NOTICE`, `README.md`):** Explicitly prohibits unauthorized app-store re-uploads/repackaging and reaffirms 100% unpaid, freewill, voluntary noncommercial collaboration with zero AI voice training.
- **Full Nepali (`ne-NP`) A1–C1 Curriculum Expansion:** Preserves all 16 existing verified Nepali Foundations entries (`ne_v1`..`ne_v16`), 4 verified lessons, and 32 bundled offline WAV clips completely untouched, while expanding `language_packs/nepali/` and `assets/language_packs/ne_np_beginner_v1.json` across the **full 5 CEFR sections (A1–C1), all 27 canonical units, all 116 canonical lessons, and all 270 canonical `vocab_id`s** matching the English/Spanish skeleton — with natural Nepali (Devanagari) + Romanized pronunciation and honest `DRAFT_NEEDS_REVIEW` / `origin: "community_draft"` tags so native speakers can confirm, refine honorifics (*तँ / तिमी / तपाईं*), or voice words via **Train Voice** & 👍/👎 feedback.
- **Subtle Nepal-Inspired Multicolor UI Polish:** Refines light and dark themes with restrained **Nepal Crimson** (`#DC143C` / softened `#C81E45`), **Deep Himalayan Blue** (`#003893`), and muted **Marigold / Prayer-Flag / Rhododendron** accents over crisp off-white and deep slate surfaces so Devanagari and Latin scripts stay clean and readable on mobile and desktop.
- **Native Desktop Installers (Installable, Not Portable):** GitHub Releases now ship native installers for every desktop OS alongside the Android APK:
  - **Windows (x64):** `lilon-v4.1.0-windows-x64-setup.exe` (Inno Setup wizard with Start Menu, Desktop shortcut, and Add/Remove Programs uninstaller)
  - **Linux (x64):** `lilon-v4.1.0-linux-x64.deb` (`sudo apt install ./lilon-v4.1.0-linux-x64.deb` — installs `/opt/lilon/`, `/usr/local/bin/lilon`, and Applications menu launcher)
  - **macOS:** `lilon-v4.1.0-macos.dmg` (drag `LILON.app` into `Applications`)

## Community Course Builder, Feedback Curation, Attribution & Desktop Support (v4.0.0)
- **Single-Repository Community Languages (`siwakotiutsav/lilon`):** All community-built languages and voice recordings live inside `language_packs/<lang>/` and `audio_packs/<lang>/` tagged with `origin: "community_created"` and `status: "COMMUNITY_CREATED"` / `"PENDING_REVIEW"` — sharing one `catalog.json` and one validation pipeline.
- **Strict 6-Course Lock:** Community Course Builder submissions are strictly locked out from modifying or overwriting LILON's 6 existing playable courses (**Spanish**, **Nepali**, **Nepal Bhasa**, **Tamang**, **Maithili**, **Tharu**). Contributors can bootstrap any unbuilt `COMING_SOON` language or add a new language/dialect from LILON's canonical, non-randomized English + Nepali lesson skeleton in 20-word batches (with `<20` remaining exception and local draft resume).
- **Contributor Attribution, Mascot Pairing & Community Welcome Screen:** Every community voice clip pairs the contributor's chosen LILON mascot (**Bikram, Sita, Ram, Maya, Kale, Gopi**) and voice category (`male`, `female`, `child_male`, `child_female`, `other`) with `"Voiced by LILON-<Name>"` during lesson and flashcard playback. A skip-able **Community Contributors Welcome** screen (also accessible from Profile & Train Voice) celebrates live stats, milestones, and public attributions while keeping contributor emails strictly private.
- **Weekly Automatic ETag Sync & Honest Disclaimers:** `CommunityCatalogService` automatically runs a conditional ETag check against `language_packs/catalog.json` once every **7 days** (`last_catalog_check_at`) alongside manual checks, downloading only changed SHA-256-verified audio clips without an app reinstall. All community-contributed courses and voices display *"Community-Contributed • Verified by learners, not yet linguist-reviewed"*.
- **Binary 👍 / 👎 Feedback & Self-Healing Curation:** Compact binary **👍 Correct** / **👎 Needs Improvement** controls on community translations and voices. Tapping 👎 offers *Fix just this word*, *Help with a 20-word batch*, *Report an issue*, or *Skip & move forward*, backed by automated consensus replacement scoring (`net_score`, minimum 3 votes, disapproval ratio threshold).
- **Smart Voice Capping & Diversity Pruning (`tool/prune_community_voices.py`):** Deterministically retains per word: **Top 3 `male`**, **Top 3 `female`**, **Top 2 `child`** (`child_male`/`child_female`), and **Top 1 `other`/mascot** voice, archiving pruned metadata and **never deleting the last remaining recording**.
- **Cross-Platform Desktop Support (Windows, Linux, macOS):** Enables Flutter desktop runners with `sqflite_common_ffi`, platform-guarded native audio/TTS bridges (`PlatformSupport`), and automated multi-platform GitHub Actions releases (**Android APK**, **Windows x64 & ARM64**, **Linux x64**, **macOS universal**).

## Simplified Single-Repo Architecture & Dedicated "Train Voice" Tab (v3.9.0)
- **Single-Repository Architecture (`siwakotiutsav/lilon`):** All 20 Nepal language databases (`language_packs/<language>/`) and the master catalog (`language_packs/catalog.json`) now live cleanly inside `siwakotiutsav/lilon` (the 21 experimental `lilon-languages` / `lilon-lang-*` repositories have been safely archived).
- **Clear Language Selection (`AVAILABLE TO LEARN` vs. `COMING SOON`):** Both Onboarding and the Language Catalog list playable, validated courses first (**Nepali, Tamang, Nepal Bhasa, Maithili, Tharu, Spanish**) with working **Start Learning** / **Download** buttons, followed by **Coming Soon** placeholders with zero broken download buttons.
- **Dedicated `Train Voice` Bottom Navigation Tab:**
  - Welcome screen (*"Help LILON Speak Your Language"* — authentic human pronunciation recordings, zero AI voice training).
  - Simple Contributor ID form (`Name` + private `Email` + `Language` + `Dialect` → display-only `LILON-Name` ID; emails are kept strictly private and never published to GitHub).
  - Records directly against **existing verified LILON lesson vocabulary IDs** (`RECORD / STOP / LISTEN / RERECORD / ACCEPT / SKIP`) in **20-word batches** (with automatic `<20` remaining exception), followed by *"Thank you for helping LILON! Would you like to record 20 more?"* (`Yes, 20 More` / `Finish for Now`).
  - Automatic ETag catalog updates from `siwakotiutsav/lilon/main/language_packs/catalog.json` + incremental offline audio caching + 3 community voice playback modes (**Consistent**, **Random**, **Preferred Contributor**).

## GitHub-Based Community Pronunciation System & 21-Repo Architecture (v3.7.0)
- **Multi-Repository Language Architecture:**
  - Master catalog: https://github.com/siwakotiutsav/lilon-languages (`catalog.json` + `update-catalog.yml`)
  - 20 dedicated language repositories (`siwakotiutsav/lilon-lang-nepali` through `siwakotiutsav/lilon-lang-sanskrit`), each containing `language/{manifest,vocabulary,lessons,grammar,exercises,pronunciations,contributors,sources,licenses}.json`, `scripts/{validate_audio,build_audio_pack,update_catalog}.py`, and `.github/workflows/{validate,publish}.yml`.
- **Contribute Your Voice (`ContributorStudioScreen`):** Invite-code authentication (pseudonymous, zero GitHub tokens in app), Language → Dialect → Category selection, automatic missing-first prioritization (`P1` missing vocab → `P2` missing sentences → `P3` 1-voice vocab → `P4` 1-voice sentences → `P5` alt voices), **minimum 20 recordings per batch** (with automatic `<20` remaining exception and unlimited `30/50/100+` continuation), local unfinished batch resume, explicit 5-part no-AI-training consent, and Contributor Progress tracking.
- **Automatic Catalog Updates & Incremental Offline Audio (`CommunityCatalogService`):** Conditional ETag checks on `lilon-languages/catalog.json`, SHA-256 verified incremental downloads (only new clips downloaded — no new APK needed!), 3 community voice playback modes (**Consistent Voice**, **Random Community Voice**, **Preferred Contributor**) strictly isolated by dialect, mascot playback animation, and learner error reporting.
- **Secure Free-Tier Submission Proxy:** [`community_submission_backend/server.py`](community_submission_backend/server.py) (invite verification, 30-minute expiring word reservations, WAV acoustic validation, private pending storage, GitHub `repository_dispatch`, and safe report flagging — zero Firebase, zero paid services).

## Official Google Android TTS, Optional Cloud TTS Proxy & Multilingual Speech (v3.6.0)
- **Google-Preferred Android `TextToSpeech` Native Bridge (`MainActivity.kt` + `GoogleAndroidTtsService`):** Uses Android's official `TextToSpeech` API (`com.google.android.tts` preferred when installed), dynamically enumerates real installed voices (`getVoices()`), enforces strict exact-language matching (never substitutes Hindi for Nepali or Nepali for Tamang), respects offline-only preference, and offers a one-tap **Install Voice Data** shortcut (`ACTION_INSTALL_TTS_DATA`) for missing offline Google voices (e.g. `ne-NP`).
- **Optional Google Cloud TTS Backend Proxy & Cost Guardrails (`GoogleCloudTtsService` + `cloud_tts_backend/server.py`):** **Disabled by default** (`$0/mo`), zero embedded credentials in the Flutter app, strict server-side allowlist (`ne-NP` Gemini-TTS Preview + `es-US`/`es-ES`/`en-US`/`hi-IN`/`cmn-CN` Neural2/WaveNet/Chirp 3 HD), daily/monthly character budgets, cost estimation, and local MP3 caching.
- **Configurable 5-Tier Speech Priority & Minimal Voice Settings (`Profile → Settings`):** `HUMAN_RECORDING` → `GOOGLE_ANDROID_TTS` → `GOOGLE_CLOUD_TTS` (optional) → `OPEN_SOURCE_TTS` (82 pre-generated Nepali/Maithili/Nepal Bhasa WAV clips + `sherpa-onnx` Piper) → honest `UNAVAILABLE` status, with automatic/offline/cloud/open-source mode switching, available device voice picker, and **Test Voice** preview.
- **Voice Quality Evaluation & Official Google Audit:** See [`docs/GOOGLE_TTS_VOICE_AUDIT.md`](docs/GOOGLE_TTS_VOICE_AUDIT.md) and [`docs/voice_evaluation_samples.json`](docs/voice_evaluation_samples.json).

## Universal Multilingual Audio, 82 Real Offline WAV Clips, Audio Pack Manager & Recording Studio (v3.5.0)
- **82 Real Synthesized Offline WAV Pronunciation Clips across 3 Nepal Languages** (silence-trimmed, `-1.5 dBFS` normalized, honestly marked `is_synthetic: true`, `AWAITING_NATIVE_REVIEW`):
  - **Nepali (`ne-NP`):** **32 WAV clips** (16 words + 16 example sentences, `641.2 KB`) via `sherpa-onnx` v2.0.4 Piper Chitwan int8 (`CC0-1.0`) + **2 offline Nepali Listening Comprehension exercises** (`ne_u1_l1_e6` & `ne_u2_l1_e6`).
  - **Maithili (`mai`):** **25 WAV clips** (`887.8 KB`) covering Devanagari Tatoeba greetings & beginner Wiktionary vocabulary via `sherpa-onnx` v2.0.4 + Meta MMS-TTS (`mai`, `CC-BY-NC-4.0`).
  - **Nepal Bhasa (`new`):** **25 WAV clips** (`1,782.4 KB`) covering Devanagari Kathmandu–Patan Newar beginner vocabulary via `sherpa-onnx` v2.0.4 + Meta MMS-TTS (`new`, `CC-BY-NC-4.0`).
- **Downloadable Offline `AudioPackManager` (Profile → Settings):** Install, verify (per-clip SHA-256), update, or remove offline pronunciation Audio Packs with exact sizes, coverage badges, and progress bar — removing an audio pack frees storage **without deleting lesson progress**.
- **20-Language Extensible `audio_packs/` Structure:** Every one of LILON's 20 Nepal languages has a clean `audio_packs/<language>/` manifest, source/license record, and real native-speaker recording prompts (`recording_prompts.json`) with **zero fake audio** in the remaining 17 languages without verified speech models.
- **Native-Speaker Recording & Community Review Studio:** Built directly into **Practice Hub → Native Speaker Recording Studio** (`ContributorStudioScreen` + `NativeRecordingStore`): select language & dialect, record & replay, confirm explicit speaker consent & license (`CC0-1.0` / `CC-BY-4.0`), submit into `PENDING_REVIEW`, and review/approve/export manifests without ever auto-publishing.
- **Reproducible Pipelines & Discovery Registry:**
  - Speech dataset discovery registry: [`docs/speech_resource_registry.json`](docs/speech_resource_registry.json) (auditing OpenSLR 143/54/43, Mozilla Data Collective Nwāchā Munā, FLEURS, Common Voice, AI4Bharat IndicVoices, and Meta MMS-TTS)
  - Audio generation & DSP pipelines: [`tool/generate_audio_packs.dart`](tool/generate_audio_packs.dart) & [`tool/generate_mms_audio_packs.dart`](tool/generate_mms_audio_packs.dart)
  - Language-specific TTS training & export pipeline: [`tool/train_tts_pipeline.py`](tool/train_tts_pipeline.py)
  - 24-Language Capability Matrix: [`docs/LANGUAGE_SPEECH_CAPABILITIES.md`](docs/LANGUAGE_SPEECH_CAPABILITIES.md)
- **5-Tier Universal Audio Router, Replay Buttons & Speeds (`0.75x` / `1.0x` / `1.25x`):** Verified Native Recording → Pre-Generated Language Audio Pack → Live Offline `sherpa-onnx` TTS → Strictly Validated Android System TTS (zero wrong-language fallback!) → Honest unavailable notice, plus Gopi the Parrot Listen → Record → Replay → Compare.

## Downloadable Language Courses (v3.2.0–v3.5.0)

| Language | Variety / Dialect | Units | Lessons | Vocab | Exercises | Pack Size | Verification Status | Speech / Audio |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- | :--- |
| **Spanish** *(pre-bundled)* | Latin American (`es-MX`) / Spain (`es-ES`) | 27 | 116 | 270+ | 928 | Built-in | `PUBLISHED` | Verified TTS + Whisper ASR |
| **Nepali** | Standard Nepali (`ne-NP`) | 2 | 4 | 16 | 21 | ~60 KB | `VERIFIED` | **32 WAV clips offline** + Piper int8 TTS + strict Android `ne-NP` TTS + Whisper ASR (`EXPERIMENTAL`) |
| **Nepal Bhasa (Newari)** | Kathmandu–Patan (`new_kathmandu_patan`, ISO `new`) | 20 | 93 | 457 | 558 | ~638 KB | `LINGUIST_REVIEW_REQUIRED` | **25 MMS-TTS WAV clips offline** (`AWAITING_NATIVE_REVIEW`); ASR disabled |
| **Tamang** | Western Tamang — Sahu (`tamang_western`, ISO `tdg`) | 18 | 77 | 373 | 462 | ~502 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Native Recording Studio ready; `taj` never mixed) |
| **Maithili** | Standard Mithila/Janakpur (`mai_nepal_standard`, ISO `mai`) | 14 | 39 | 181 | 234 | ~289 KB | `LINGUIST_REVIEW_REQUIRED` | **25 MMS-TTS WAV clips offline** (`AWAITING_NATIVE_REVIEW`); ASR disabled |
| **Tharu** | Kathoriya Tharu (`tharu_kathoriya`, ISO `tkt`, Kailali) | 9 | 17 | 71 | 102 | ~110 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Native Recording Studio ready; `thl` never mixed) |

### Structured Language Databases in GitHub (`language_packs/`)
Source-controlled, reproducible language databases live under:
- `language_packs/tamang/`
- `language_packs/maithili/`
- `language_packs/tharu/`
- `language_packs/nepal_bhasa/`

Each directory includes `manifest.json`, `vocabulary.json`, `grammar.json`, `lessons.json`, `exercises.json`, `sources.json`, `licenses.json`, and an automated `validation_report.json`. Reproducible build and validation scripts are maintained in `tool/build_language_packs.dart` and `tool/validate_language_packs.dart`.

### Linguistic Sources & Attribution
- **Austin Hale (1973)**, *Wordlists in Selected Languages of Nepal* via [`lexibank/halenepal`](https://github.com/lexibank/halenepal) (`CC-BY-4.0`) — Western Tamang (`SahuTamang`, `tdg`), Kathmandu Valley Newar (`Newar`, `new`), and aligned `Nepali` glosses.
- **Liu et al. (2023)**, *Comparative Wordlist of Newari Varieties* via [`lexibank/liunewari`](https://github.com/lexibank/liunewari) (`CC-BY-4.0`) — `KathmanduNewari` only (`DolakhaNewari` strictly excluded to avoid dialect mixing).
- **English Wiktionary** (`CC-BY-SA-4.0`) — `Category:Newar_lemmas` and `Category:Maithili_lemmas` Devanagari entries.
- **Grierson (1928)**, *Linguistic Survey of India* CLDF via [`lexibank/lsi`](https://github.com/lexibank/lsi) (`CC-BY-4.0`) — `BIHARIMAITHILI` (`mai`) and aligned Nepali glosses.
- **Tatoeba** (`CC-BY-2.0 FR`, contributor attribution including `cueyayotl`) — verified Devanagari Maithili greeting & introduction sentences.
- **ASJP Database v20** CLDF via [`lexibank/asjp`](https://github.com/lexibank/asjp) (`CC-BY-4.0`) — `THARU_KATHARIYA` (`tkt`, Kailali) Swadesh-100 core vocabulary.
- **Intentionally Excluded Datasets:** Synthetic LLM corpora (`NepTam80k-synthetic-data`, `prajwal-panth/tharu-chat`), evaluation-only benchmarks (`FLORES-200`, `NepTam20k-standard-test`), and corpora lacking an explicit redistribution license (`ilprl/nwacha-muna` audio).

---

## Core Architecture & Features
- **One Learning Engine, Multiple Language Databases:** Shared Teach-First vocabulary cards, Word Bank, Multiple Choice, Match Pairs, Fill-in-the-Blank, Flashcards, SM-2 SRS, Streaks, Mid-Lesson Checkpoints, and strictly isolated per-language SQLite v4 progress.
- **Six Original LILON Mascots:** **Bikram**, **Sita**, **Ram**, **Maya** (with verified modular cultural clothing packs for Tamang, Newar, Gurung, Magar, Limbu, Maithili, Dangaura Tharu, and LILON Neutral Attire), plus **Kale** (Dog) and **Gopi** (Parrot).
- **Retrieval-Grounded Bilingual AI Tutor:** Answers questions in English or Nepali directly from the active installed language pack (with source citations and review badges) and explicitly refuses to guess or fabricate unverified translations.
- **Dynamic Multilingual `sherpa-onnx` Whisper Architecture:** Verified offline ASR for Spanish/English and experimental Whisper ASR for Nepali/Hindi/Mandarin; gracefully disabled for languages lacking verified models or native audio.

## Development & Verification
```bash
dart run tool/validate_language_packs.dart
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
