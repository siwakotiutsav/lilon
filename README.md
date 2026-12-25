# LILON — Learn Indigenous Languages of Nepal 🇳🇵

**"Speak Your Roots."**

LILON (*working brand name pending final trademark clearance*) is a noncommercial, **100% offline-first multilingual language-learning Android platform** built by extending our verified Spanish learning engine into a modular architecture focused primarily on Nepal's indigenous and regional languages.

---

## Core Architecture & Features (v3.0.0)
- **One Learning Engine, Multiple Modular Language Packs:** Preserves the complete, working learning engine (2-phase Learn Words → Quiz flow, tactile 3D Word Bank tiles, Multiple Choice, Match Pairs, Fill-in-the-Blank, Verb Conjugation, Flashcards, SM-2 SRS, Streaks & Streak Freezes, Mid-Lesson Checkpoints, `NEW WORD` tap-to-reveal hints, and animations) while loading language content lazily from modular, versioned, SHA-256-verified packs.
- **Full Spanish A1–C1 Course Preserved 100% Intact:** All 5 CEFR sections, 27 units, 116 lessons, 928 exercises, offline TTS (`es-MX` / `es-ES`), and hands-free Spanish-locked multilingual Whisper (`sherpa_onnx`, int8) with Auto-VAD (~1.2s silence stop) & live green word highlighting remain untouched and fully functional.
- **Verified Beginner Nepali Pack (`ne-NP`) + Nepal-First Language Catalog:** Includes a modular installable **Beginner Nepali Foundations** pack (`v1.0.0`, Devanagari + phonetic transliteration) and catalogs 20 candidate languages of Nepal with distinct dialects/varieties tracked separately (e.g., Eastern vs Western Tamang; Dangaura, Rana, Chitwania & Kochila Tharu; Magar Dhut, Kham & Kaike; Western & Eastern Gurung; Bantawa as one distinct Rai language) and honest availability statuses (*Available*, *Beginner course available*, *In development*, *Community contributions needed*).
- **Independent Multi-Language Progress (SQLite Schema v4):** Learn multiple languages with a recommended Primary Language; XP, completed lessons, SRS mastery, seen words, and mid-lesson checkpoints are isolated per `language_id`. Deleting a language pack frees storage without ever deleting learning progress.
- **Built-In Multilingual Interface:** English (`en`) and नेपाली (`ne`) built-in, plus configurable Spanish (`es`), Hindi (`hi`), and Mandarin Chinese (`zh`), separated cleanly from known & learning languages.
- **Four Modular LILON Human Mascots + Verified Cultural Clothing Packs:** Meet **Bikram** (Adult Male), **Sita** (Adult Female), **Aarav** (Young Boy), and **Maya** (Young Girl) with separated cultural attire layers (*Newar Haku Patasi / Bhadgaunle topi*, *Tamang Syama / Bhangra*, *Gurung Ghalek / Bhangra*, *Magar Ghalek / Bhangra*, *Limbu Mekhli / Dhaka topi*, *Maithili Sari / Paag*, *Dangaura Tharu Choliya & Lehenga*) and neutral LILON attire whenever a variety does not yet have verified dress references.
- **Retrieval-Grounded Offline AI Language Tutor:** Answers strictly from verified vocabulary, grammar rules, conjugation tables, and capability records in the installed pack—never fabricates translations or unverified linguistic facts.
- **Verified Speech Capability Registry:** Independently tracks `text_lessons`, `native_audio`, `tts_verified`, `asr_verified`, and `pronunciation_scoring_verified` per language/dialect and gracefully disables unsupported speech features.

## Development & Verification
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
