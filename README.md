# SpanishLingo Offline 🇪🇸🦉

A **100% offline-first, Spanish-only** language learning Android app built with Flutter, inspired by Duolingo's playful UI, tactile 3D animations, and gamification — with **zero restrictions** (no hearts/lives, no ads, no paywalls, all A1–C1 units unlocked).

## Highlights
- **Full A1–C1 Curriculum Offline:** 5 CEFR sections, 27 units, 116 lessons, 812 interactive exercises, 270 curated vocabulary items, and 27 unit guidebooks stored as modular JSON assets under `assets/curriculum/`.
- **All 7 Core Exercise Types:** Word Bank translation, Free-Text translation with Spanish accent toolbar (`á é í ó ú ñ ¿ ¡`), Multiple Choice, Listening Comprehension (normal 1.0x + slow turtle 0.65x), Match Pairs (timed/untimed), Fill-in-the-Blank, and Verb Conjugation pronoun drills.
- **Offline Storage & Backup:** SQLite (`sqflite`) tracks XP, streaks, daily goals, completed lessons, accuracy, and SM-2 Spaced Repetition intervals completely offline, with full JSON Export/Import backup in Profile → Settings.
- **Offline Spanish Audio & Optional Speaking:** Android built-in TTS (`flutter_tts`) supporting `es-MX` and `es-ES` dialects at 1.0x and 0.65x speed, plus optional on-device `speech_to_text` speaking drills with graceful fallback.
- **5-Tab Navigation:** Learn (winding skill tree + Guidebooks), Practice Hub (SRS weak-word quiz, Listening/Speaking drills, Verb Conjugation trainer, SM-2 Flashcards), Sounds (Spanish vowels, tricky consonants, accent rules), Vocab Dictionary (searchable A1–C1 bank), and Profile (35-day streak calendar, light/dark mode, JSON backup).

## Development
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
