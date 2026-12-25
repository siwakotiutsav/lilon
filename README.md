# LILON — Learn Indigenous Languages of Nepal 🇳🇵

**"Speak Your Roots."**

**Public Repository:** https://github.com/siwakotiutsav/lilon

LILON (*working brand name pending final trademark clearance*) is a **noncommercial, offline-first multilingual language-learning Android platform** built on our verified Spanish learning engine and expanded to preserve and teach Nepal's indigenous and regional languages.

> **Licensing & Data Transparency:** LILON is developed publicly as a noncommercial hobby and educational initiative. Individual third-party speech models (`sherpa-onnx`: Apache-2.0, OpenAI Whisper weights: MIT) and external linguistic datasets retain their own respective licenses and redistribution terms. LILON never bundles unlicensed corpora or claims unsupported speech accuracy.

---

## Highlights (v3.1.0)
- **Original Nepal-Inspired App Icon:** Clean, rounded adaptive Android icon combining an open book, Himalayan mountain silhouette, and speech bubble in Himalayan blue, deep crimson red, warm white, and subtle gold (`48px`–`512px` + adaptive foreground/background layers).
- **Effortless Offline Nepali Beginner Pack (`ne-NP`):** Clearly labeled **Beginner Course Available** (*Beginner Foundations: 2 Units • 4 Lessons*) with a direct one-tap **"Download Nepali"** → **"Start Learning"** flow directly on the language catalog card, validating manifest + SHA-256 offline with zero internet required.
- **Six Original LILON Mascots:**
  1. **Bikram** (Adult male guide) — modular verified cultural clothing
  2. **Sita** (Adult female mentor) — modular verified cultural clothing
  3. **Ram** (Young boy learner, safely migrated from legacy *Aarav*) — modular verified cultural clothing
  4. **Maya** (Young girl explorer) — modular verified cultural clothing
  5. **Kale** (Friendly loyal black Nepal dog with crimson-gold collar) — streaks, combos & celebrations
  6. **Gopi** (Cheerful green Nepal parrot with coral beak) — pronunciation, speaking & listening guide
- **Dynamic Multilingual `sherpa-onnx` Whisper Architecture:** Removed hardcoded Spanish locking so `WhisperIsolateEngine` dynamically configures explicit Whisper language codes from the **Speech Capability Registry** (`es`, `en` verified; `ne`, `hi`, `zh` experimental), supports both **Whisper Tiny int8 (~99 MB)** and **Whisper Base int8 (~153 MB)** with download progress, cancellation, SHA-256 verification, and removal, and adds full Unicode Devanagari/CJK/Latin normalization in `SpeechGrader`. All 19 indigenous languages of Nepal remain honestly flagged as unsupported for ASR/TTS until dedicated models or native recordings exist.
- **Complete Spanish A1–C1 Course Preserved 100% Intact:** All 5 CEFR sections, 27 units, 116 lessons, 928 exercises, zero-typing Word Bank flow, `NEW WORD` hints, offline TTS (`es-MX`/`es-ES`), hands-free Auto-VAD Whisper speaking, SM-2 SRS, flashcards, mid-lesson checkpoints, and independent per-language SQLite v4 progress.

## Development & Verification
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
