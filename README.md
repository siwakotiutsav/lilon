# SpanishLingo Offline 🇪🇸🦜 (v2.0.0)

A **100% offline-first, speaking-first Spanish learning Android app** built with Flutter, inspired by Duolingo's playful UI, expressive character cast, tactile 3D animations, and gamification — with **zero restrictions** (no hearts/lives, no ads, no paywalls, all A1–C1 units unlocked, and zero free-text typing required in active lessons).

## What's New in v2.0.0
- **100% Zero-Typing, Speaking-First Lessons:** All active lessons use tactile 3D **Word Bank** tiles (with spring bounce animations and smart distractors), **Multiple Choice**, **Listening Word Bank**, **Fill-in-the-Blank**, **Match Pairs**, **Verb Conjugation**, and optional **On-Device Speaking Drills** (`speech_to_text`) with one-tap `"Can't speak now"` / `"Can't listen now"` skips and graceful offline fallback.
- **Duolingo-Style "NEW WORD" Hints & Tap-to-Reveal Tooltips:** SQLite tracks every completed vocabulary word in `seen_words`. Unseen words automatically show a dotted underline, gold-purple tint, and `NEW WORD` badge. Tap any Spanish prompt word (or tap ⓘ / long-press any Spanish Word Bank tile) for a zero-penalty inline meaning, simple phonetic hint, and instant offline TTS audio.
- **5-Character Expressive Vector Cast + Profile Avatar Picker:** Learn alongside **Tuki** (Toucan), **Sol** (Owl), **Lucho** (Llama), **Zorro** (Fox), and **Luna** (Cat) cycling across exercises with reactive moods (`neutral`, `happy`, `thinking`, `encouraging`, `celebrating`). Pick your favorite companion in **Profile → Profile Avatar**!
- **Floating "Continue" CTA, Streak Shine & Mistake Review Loop:** Jump right back into mid-lesson SQLite checkpoints or your next unfinished lesson from the floating Learn button, watch the lesson progress bar shine on `"3+ in a row!"` streaks, and master missed questions at the end of each lesson.
- **Zero-Token Public Releases Updater:** Strictly manual **Settings → App Updates** checks `https://api.github.com/repos/siwakotiutsav/spanish-lingo-releases/releases/latest` anonymously (no GitHub PAT needed in-app), downloads the latest public APK with a live progress bar, and opens the Android installer, with graceful offline, timeout, and rate-limit handling.
- **Full Offline A1–C1 Curriculum & JSON Backup:** 5 CEFR sections, 27 units, 116 lessons, 928 exercises, 270 curated vocabulary items, 27 guidebooks, SM-2 spaced repetition, Daily Streak Freeze protection, and backward-compatible `.json` Export/Import backup (including `seen_words`, checkpoints, and chosen avatar).

## Development & Verification
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
