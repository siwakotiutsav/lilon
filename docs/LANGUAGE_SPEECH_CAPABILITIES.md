# LILON Multilingual Speech & Audio Capability Report (v3.5.0)

> **Scholarly & Engineering Honesty Notice:**
> LILON strictly separates **Audio Playback**, **Offline TTS (`sherpa-onnx` VITS)**, **Android System TTS**, **ASR (`sherpa-onnx` Whisper)**, and **Pronunciation Assessment**.
> - LILON **NEVER** falls back to an unrelated language (e.g., Hindi or Spanish) to speak Nepali or any indigenous language of Nepal.
> - Acoustic quality cannot be declared `WORKING` solely from automated unit tests; models without native-speaker acoustic evaluation on Android remain labeled `EXPERIMENTAL` or `NATIVE REVIEW REQUIRED`.
> - Status definitions: **`WORKING`** (verified on Android / production active), **`EXPERIMENTAL`** (real compatible model integrated in code, requires on-device acoustic / native-speaker validation), **`NATIVE REVIEW REQUIRED`** (upstream model exists, e.g., Meta MMS `CC-BY-NC-4.0`, requires `sherpa-onnx` ONNX packaging + native-speaker validation before runtime playback), **`UNAVAILABLE`** (no validated model or licensed native audio exists yet).

---

## 1. Root Cause of Silent Non-Spanish Lessons (Fixed in v3.3.0)
1. `lib/models/language_models.dart` had `ttsVerified: false` and `ttsLocale: null` for Nepali (`ne-NP`).
2. `lib/state/app_state.dart` set `audio.ttsEnabled = activeSpeechCapabilities.ttsVerified` (`false` for all non-Spanish languages).
3. `lib/services/audio_service.dart` only wrapped `flutter_tts` and returned silently when `ttsEnabled == false`, with no `sherpa-onnx` `OfflineTts` engine, no WAV/MP3 playback engine, no playback speed control (`0.75x / 1.0x / 1.25x`), and no honest unavailable message.
4. `sherpa_onnx` v2.0.4 deprecated and ignores `espeak-ng-data` (`dataDir`); fixed for Nepali via `NepaliDevanagariPhonemizer` feeding exact `tokens.txt` IPA Unicode codepoints into `OfflineTtsGenerationConfig(phonemeCodepoints: ...)`.

---

## 2. Complete 24-Language Capability Matrix (20 Nepal + 4 Core Languages)

| # | Language | Dialect / Variety | Native Audio | Offline TTS (`sherpa-onnx`) | Android TTS | Online TTS | ASR (`sherpa-onnx` Whisper) | Pronunciation Assessment | Candidate / Active Model Source | License | Download Size | Verification Status |
| :-: | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- | :--- | :---: | :--- |
| 1 | **Nepali** | Standard (`ne-NP`) | No *(32 synthetic WAV clips offline: 16 words + 16 sentences, `641.2 KB`)* | **Yes** (`vits-piper-ne_NP-chitwan-medium-int8`) | **Yes** (`ne-NP`, strict check) | No | **Yes** (`whisper-base`, `ne`) | No | `k2-fsa/sherpa-onnx` `tts-models` (OHF-Voice Chitwan / OpenSLR-43 Google) | `CC0-1.0` / `CC-BY-SA-4.0` | 641 KB (Audio Pack) / 20.2 MB (TTS) / 153 MB (ASR) | **`EXPERIMENTAL`** *(32 WAVs + 2 listening drills offline; on-device native review required)* |
| 2 | **Tamang** | Western (`tdg`, Sahu) | No *(recording prompts ready)* | No | No | No | No | No | None verified for `tdg` *(Eastern `taj` never mixed)* | — | — | **`DATA UNAVAILABLE`** |
| 2b | **Tamang** | Eastern (`taj`) | No | Candidate (`facebook/mms-tts-taj`) | No | No | No | No | `facebook/mms-tts-taj` (ONNX: `willwade/mms-tts-multilingual-models-onnx`) | `CC-BY-NC-4.0` | ~114 MB | **`AWAITING NATIVE REVIEW`** |
| 3 | **Nepal Bhasa (Newari)** | Kathmandu–Patan (`new`) | No *(25 synthetic WAV clips offline, `1.74 MB`; Nwāchā Munā is ASR-only)* | **Audio Pack** (`facebook/mms-tts-new` via `sherpa-onnx` v2.0.4) | No | No | No *(Nwāchā Munā ASR candidate)* | No | `facebook/mms-tts-new` (`willwade` ONNX) + Mozilla Data Collective Nwāchā Munā (`cmssxpm5q02ylmf07ro4vzrls`) | `CC-BY-NC-4.0` | 1.74 MB (25-clip Audio Pack) | **`AWAITING NATIVE REVIEW`** *(25 real WAVs synthesized & offline-playable; native Newar QA required)* |
| 4 | **Maithili** | Standard Nepal/Mithila (`mai`) | No *(25 synthetic WAV clips offline, `887.8 KB`)* | **Audio Pack** (`facebook/mms-tts-mai` via `sherpa-onnx` v2.0.4) | No | No | No *(IndicVoices candidate)* | No | `facebook/mms-tts-mai` (`willwade` ONNX) + AI4Bharat IndicVoices | `CC-BY-NC-4.0` / `CC-BY-4.0` | 888 KB (25-clip Audio Pack) | **`AWAITING NATIVE REVIEW`** *(25 real WAVs synthesized & offline-playable; native Janakpur QA required)* |
| 5 | **Bhojpuri** | Nepal Bhojpuri (`bho`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 6 | **Awadhi** | Nepal Awadhi (`awa`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-awa` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 7 | **Tharu** | Kathoriya (`tkt`, Kailali) | No | No | No | No | No | No | None for `tkt` *(Dangaura `thl` never mixed)* | — | — | **`UNAVAILABLE`** |
| 7b | **Tharu** | Dangaura (`thl`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-thl` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 8 | **Limbu (Yakthung)** | Panthare / Phedappe (`lif`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-lif` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 9 | **Gurung (Tamu)** | Western / Eastern (`gvr`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 10 | **Magar** | Dhut / Kham / Kaike (`mgp`/`mrd`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 11 | **Sherpa** | Solukhumbu (`xsr`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-xsr` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 12 | **Doteli** | Standard (`dty`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 13 | **Santali** | Nepal Santali (`sat`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 14 | **Rajbanshi** | Nepal Rajbanshi (`rjs`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 15 | **Bantawa (Rai)** | Bhojpur (`bap`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 16 | **Sunuwar (Koints)** | Koints (`suz`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-suz` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 17 | **Chepang** | Central (`cdm`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 18 | **Dhimal** | Eastern / Western (`dhi`) | No | Pending conversion | No | No | No | No | `facebook/mms-tts-dhi` (ONNX: OpenVoiceOS) | `CC-BY-NC-4.0` | ~114 MB | **`NATIVE REVIEW REQUIRED`** |
| 19 | **Thakali** | Thak Khola (`ths`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 20 | **Sanskrit** | Classical (`sa`) | No | No | No | No | No | No | None | — | — | **`UNAVAILABLE`** |
| 21 | **Spanish** *(Core)* | LatAm (`es-MX`) / Spain (`es-ES`) | No | **Yes** (`vits-piper-es_MX-ald-medium-int8`) | **Yes** (`es-MX` / `es-ES`) | No | **Yes** (`whisper-tiny`, `es`) | No *(word-level transcript match only)* | Android TTS + `k2-fsa/sherpa-onnx` Piper + Whisper | MIT / CC0 | 20.3 MB (TTS) / 99 MB (ASR) | **`WORKING`** |
| 22 | **English** *(Core)* | International (`en-US`) | No | **Yes** (`vits-piper-en_US-amy-medium-int8`) | **Yes** (`en-US`) | No | **Yes** (`whisper-tiny`, `en`) | No | Android TTS + `k2-fsa/sherpa-onnx` Piper + Whisper | MIT / CC0 | 20.1 MB (TTS) / 99 MB (ASR) | **`WORKING`** *(course in development)* |
| 23 | **Hindi** *(Core)* | Standard (`hi-IN`) | No | **Yes** (`vits-piper-hi_IN-rohan-medium-int8`) | **Yes** (`hi-IN`) | No | **Yes** (`whisper-base`, `hi`) | No | Android TTS + `k2-fsa/sherpa-onnx` Piper + Whisper | MIT / CC0 | 20.1 MB (TTS) / 153 MB (ASR) | **`EXPERIMENTAL`** *(course in development)* |
| 24 | **Mandarin Chinese** *(Core)* | Standard (`zh-CN`) | No | **Yes** (`vits-piper-zh_CN-huayan-medium`) | **Yes** (`zh-CN`) | No | **Yes** (`whisper-base`, `zh`) | No | Android TTS + `k2-fsa/sherpa-onnx` Piper + Whisper | MIT / CC0 | 64.1 MB (TTS) / 153 MB (ASR) | **`EXPERIMENTAL`** *(course in development)* |
