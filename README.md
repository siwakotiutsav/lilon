# SpanishLingo Offline 🇪🇸🦜 (v2.1.0)

A **100% offline-first, speaking-first Spanish learning Android app** built with Flutter, inspired by Duolingo's playful UI, expressive character cast, tactile 3D animations, and gamification — with **zero restrictions** (no hearts/lives, no ads, no paywalls, all A1–C1 units unlocked, and zero free-text typing required in active lessons).

## What's New in v2.1.0 — Offline Multilingual Whisper + Auto-VAD + Live Word Highlighting
- **On-Demand Multilingual Whisper (`sherpa_onnx`, int8, Spanish-Locked):** Replaced Android's unreliable `speech_to_text` with an optional, on-demand quantized `int8` multilingual Whisper `tiny` engine (`language: 'es'`, `task: 'transcribe'`) running on a **persistent background Isolate** so UI animations never drop frames. Download (~99 MB) anytime from **Profile → Speaking Engine** or right inside a speaking card with a live progress bar and cryptographic **SHA-256 integrity check**—keeping the base APK lightweight.
- **Hands-Free Auto-VAD & Silence Detection (No Stop Button):** Automatically arms the microphone on speaking exercises with a live pulsing mic orb, keeps a 320ms pre-speech buffer so initial syllables are never clipped, and **auto-stops after ~1.2 seconds of silence** when you finish speaking.
- **Duolingo-Style Live Word Highlighting & Fuzzy ~80% Auto-Advance:** Normalizes accents, punctuation, and casing (`¿Cómo estás?` → `como estas`), turns each matched Spanish word **emerald green in real time** as Whisper decodes, forgives minor learner phonetic/accent slips, and **auto-advances** with haptic feedback, chime, and the sliding **Correct!** banner the moment you reach **80%+** word match.
- **Graceful Fallback:** If you haven't downloaded the Whisper voice pack yet, every speaking card offers a one-tap `"Download Offline Spanish Voice"` button, an offline self-check fallback, and `"Can't speak now"` skip.

## Core v2.0.0 Features Preserved
- **100% Zero-Typing, Speaking-First Lessons:** Tactile 3D Word Bank tiles with spring animations & smart distractors, Multiple Choice, Listening Word Bank, Fill-in-the-Blank, Match Pairs, Verb Conjugation, and Hands-Free Speaking Drills.
- **Duolingo-Style "NEW WORD" Hints & Tap-to-Reveal Tooltips:** SQLite `seen_words` tracking, dotted-underline `NEW WORD` badge, and zero-penalty inline meaning + phonetic + offline TTS popovers.
- **5-Character Expressive Vector Cast + Profile Avatar Picker:** **Tuki** (Toucan), **Sol** (Owl), **Lucho** (Llama), **Zorro** (Fox), and **Luna** (Cat) cycling through lessons with reactive moods and persistent Profile Avatar selection.
- **Floating "Continue" CTA, Mid-Lesson Checkpoints & Mistake Review Loop:** Resume any unfinished lesson at the exact Learn Words card or Quiz step, watch the progress bar shine on streaks, and review missed questions at the end of each lesson.
- **Zero-Token Public Releases Updater:** Strictly manual **Profile → App Updates** checks `https://api.github.com/repos/siwakotiutsav/spanish-lingo-releases/releases/latest` anonymously with graceful offline, timeout, and rate-limit handling.
- **Full Offline A1–C1 Curriculum & JSON Backup:** 5 CEFR sections, 27 units, 116 lessons, 928 exercises, 270 curated vocabulary items, 27 guidebooks, SM-2 spaced repetition, Daily Streak Freeze protection, and backward-compatible `.json` Export/Import backup.

## Development & Verification
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
