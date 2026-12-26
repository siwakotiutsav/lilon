# LILON — Learn Indigenous Languages of Nepal 🇳🇵

**"Speak Your Roots."**

**Public Repository:** https://github.com/siwakotiutsav/lilon

LILON (*working brand name pending final trademark clearance*) is a **noncommercial, offline-first multilingual language-learning Android platform** built on our verified Spanish learning engine and expanded to preserve and teach Nepal's indigenous and regional languages.

> **Licensing & Scholarly Transparency:** LILON is developed publicly as a noncommercial hobby and educational initiative. Every vocabulary item, lesson, and exercise in LILON's downloadable Nepal language packs is traceable to openly licensed linguistic corpora (`CC-BY-4.0`, `CC-BY-SA-4.0`, `CC-BY-2.0 FR`). Automated validation checks structure, Unicode, distractor safety, and attribution — **it is NOT native-speaker verification**. Courses generated from open linguistic corpora are clearly labeled `LINGUIST_REVIEW_REQUIRED` (*Source-Checked • Awaiting Native Review*) until reviewed by native speakers and linguists.

---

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
