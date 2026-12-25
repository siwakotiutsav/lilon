# LILON — Learn Indigenous Languages of Nepal 🇳🇵

**"Speak Your Roots."**

**Public Repository:** https://github.com/siwakotiutsav/lilon

LILON (*working brand name pending final trademark clearance*) is a **noncommercial, offline-first multilingual language-learning Android platform** built on our verified Spanish learning engine and expanded to preserve and teach Nepal's indigenous and regional languages.

> **Licensing & Scholarly Transparency:** LILON is developed publicly as a noncommercial hobby and educational initiative. Every vocabulary item, lesson, and exercise in LILON's downloadable Nepal language packs is traceable to openly licensed linguistic corpora (`CC-BY-4.0`, `CC-BY-SA-4.0`, `CC-BY-2.0 FR`). Automated validation checks structure, Unicode, distractor safety, and attribution — **it is NOT native-speaker verification**. Courses generated from open linguistic corpora are clearly labeled `LINGUIST_REVIEW_REQUIRED` (*Source-Checked • Awaiting Native Review*) until reviewed by native speakers and linguists.

---

## Universal Multilingual Audio & Speech Architecture (v3.3.0)
- **Nepali Audio Fixed (`ne-NP`):** Nepali lessons now speak words and sentences aloud via a 5-tier universal audio router:
  1. Verified native-speaker recordings (local/bundled audio clips)
  2. On-demand offline **`sherpa-onnx` Piper neural TTS** (`vits-piper-ne_NP-chitwan-medium-int8`, **20.2 MB**, `CC0-1.0` — using `NepaliDevanagariPhonemizer` with `OfflineTtsGenerationConfig.phonemeCodepoints` so it works 100% offline on `sherpa_onnx` v2.0+ without GPL `espeak-ng`)
  3. Strictly validated Android system TTS (`ne-NP` only — **never** substitutes Hindi or Spanish!)
  4. Optional online TTS (disabled by default)
  5. Honest unavailable message (`"Pronunciation audio is not available for this lesson yet."`)
- **Tap-to-Hear, Replay & Speed Controls (`0.75x` / `1.0x` / `1.25x`):** Integrated across Lesson Cards, Dictionary, Guidebooks, and Practice Hub with loading states and non-overlapping playback.
- **Gopi the Parrot Speaking & Comparison Companion:** Learners can hear reference audio, record their own voice, and replay to compare side-by-side without fabricated pronunciation percentages.
- **24-Language Capability Matrix:** See [`docs/LANGUAGE_SPEECH_CAPABILITIES.md`](docs/LANGUAGE_SPEECH_CAPABILITIES.md) for verified model availability, licenses, download sizes, and `WORKING` / `EXPERIMENTAL` / `NATIVE REVIEW REQUIRED` / `UNAVAILABLE` status across all 20 Nepal + 4 core languages.

## Downloadable Language Courses (v3.2.0–v3.3.0)

| Language | Variety / Dialect | Units | Lessons | Vocab | Exercises | Pack Size | Verification Status | Speech / Audio |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- | :--- |
| **Spanish** *(pre-bundled)* | Latin American (`es-MX`) / Spain (`es-ES`) | 27 | 116 | 270+ | 928 | Built-in | `PUBLISHED` | Verified TTS + Whisper ASR |
| **Nepali** | Standard Nepali (`ne-NP`) | 2 | 4 | 16 | 19 | ~21 KB | `VERIFIED` | Experimental Whisper ASR (`ne`); TTS disabled |
| **Nepal Bhasa (Newari)** | Kathmandu–Patan (`new_kathmandu_patan`, ISO `new`) | 20 | 93 | 457 | 558 | ~613 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Audio/ASR disabled) |
| **Tamang** | Western Tamang — Sahu (`tamang_western`, ISO `tdg`) | 18 | 77 | 373 | 462 | ~502 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Audio/ASR disabled) |
| **Maithili** | Standard Mithila/Janakpur (`mai_nepal_standard`, ISO `mai`) | 14 | 39 | 181 | 234 | ~265 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Audio/ASR disabled) |
| **Tharu** | Kathoriya Tharu (`tharu_kathoriya`, ISO `tkt`, Kailali) | 9 | 17 | 71 | 102 | ~110 KB | `LINGUIST_REVIEW_REQUIRED` | Text-only offline (Audio/ASR disabled) |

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
