# LILON Official Google TTS Voice Audit & Architecture (v3.6.0)

> **Linguistic Honesty Notice:**
> LILON checks official Google Android `TextToSpeech` (`com.google.android.tts`) and Google Cloud Text-to-Speech (`texttospeech.googleapis.com/v1`) support strictly by exact BCP-47 language code.
> - **NEVER** substitutes Hindi (`hi-IN`) for Nepali (`ne-NP`), Nepali for Tamang (`tdg`), or Hindi for Maithili (`mai`).
> - **NEVER** embeds Google Cloud API keys or service account credentials in the Flutter client.
> - **NEVER** claims native-quality pronunciation without native-speaker evaluation.

---

## 1. Speech Engine Priority Chain (Configurable in Profile → Settings)
1. **`HUMAN_RECORDING`** — Verified native-speaker recording (`voice_verified: true`, `is_synthetic: false`)
2. **`GOOGLE_ANDROID_TTS`** — Validated Google Speech Services (`com.google.android.tts` preferred via Android `TextToSpeech` MethodChannel, dynamic `getVoices()` enumeration, exact language matching, offline voice support, `ACTION_INSTALL_TTS_DATA` installer shortcut)
3. **`GOOGLE_CLOUD_TTS`** — Optional, **disabled-by-default** secure backend proxy (`cloud_tts_backend/server.py`) with per-day/per-month character budgets, cost estimation, and local SHA-256 caching
4. **`OPEN_SOURCE_TTS`** — Preserved offline audio packs (Nepali 32 WAVs, Maithili 25 WAVs, Nepal Bhasa 25 WAVs) & on-demand `sherpa-onnx` offline Piper VITS voices
5. **`UNAVAILABLE`** — Honest message (*"Pronunciation audio is not available for this lesson yet."*)

---

## 2. Official Google Voice Matrix — All 20 Nepal Languages + 4 Core Languages

| # | Language | BCP-47 / ISO | Google Android TTS (`com.google.android.tts`) | Google Cloud TTS (`texttospeech.googleapis.com/v1`) | Official Voice Names / Model | Offline Support | Status |
| :-: | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | **Nepali** | `ne-NP` | **Supported** *(downloadable offline voice via Android Install Voice Data)* | **Gemini-TTS Preview only** *(no legacy Standard/WaveNet/Neural2)* | Android `ne-NP` + Cloud `gemini-2.5-flash-tts` (`Kore`, `Puck`, `Aoede`) + fallback Piper Chitwan 32 WAVs | **Yes** *(Android offline pack + bundled WAVs + Piper int8)* | **`EXPERIMENTAL`** *(native Nepali acoustic QA recommended)* |
| 2 | **Tamang** | `tdg` / `taj` | Unavailable | Unavailable | None | No Google voice *(Native Recording Studio ready)* | **`UNAVAILABLE`** |
| 3 | **Nepal Bhasa** | `new` | Unavailable | Unavailable | None *(25 open-source MMS-TTS WAV clips kept as fallback)* | Offline MMS-TTS WAV pack only (`AWAITING NATIVE REVIEW`) | **`AWAITING NATIVE REVIEW`** *(Google TTS: `UNAVAILABLE`)* |
| 4 | **Maithili** | `mai` | Unavailable | Unavailable | None *(25 open-source MMS-TTS WAV clips kept as fallback)* | Offline MMS-TTS WAV pack only (`AWAITING NATIVE REVIEW`) | **`AWAITING NATIVE REVIEW`** *(Google TTS: `UNAVAILABLE`)* |
| 5 | **Bhojpuri** | `bho` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 6 | **Awadhi** | `awa` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 7 | **Tharu** | `tkt` / `thl` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 8 | **Limbu** | `lif` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 9 | **Gurung** | `gvr` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 10 | **Magar** | `mgp` / `mrd` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 11 | **Sherpa** | `xsr` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 12 | **Doteli** | `dty` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 13 | **Santali** | `sat` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 14 | **Rajbanshi** | `rjs` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 15 | **Bantawa** | `bap` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 16 | **Sunuwar** | `suz` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 17 | **Chepang** | `cdm` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 18 | **Dhimal** | `dhi` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 19 | **Thakali** | `ths` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 20 | **Sanskrit** | `sa` | Unavailable | Unavailable | None | No | **`UNAVAILABLE`** |
| 21 | **Spanish** *(Core)* | `es-MX` / `es-ES` / `es-US` | **Supported** *(offline downloadable)* | **Supported** *(Standard, WaveNet, Neural2, Chirp 3 HD, Gemini-TTS)* | `es-US-Neural2-A`, `es-ES-Neural2-A`, `es-US-Chirp3-HD-Aoede` | **Yes** | **`WORKING`** |
| 22 | **English** *(Core)* | `en-US` | **Supported** *(offline downloadable)* | **Supported** *(Standard, WaveNet, Neural2, Chirp 3 HD, Gemini-TTS)* | `en-US-Neural2-F`, `en-US-Chirp3-HD-Aoede` | **Yes** | **`WORKING`** |
| 23 | **Hindi** *(Core)* | `hi-IN` | **Supported** *(offline downloadable)* | **Supported** *(Standard, WaveNet, Neural2, Chirp 3 HD, Gemini-TTS)* | `hi-IN-Neural2-A`, `hi-IN-Chirp3-HD-Aoede` | **Yes** | **`EXPERIMENTAL`** *(course in development)* |
| 24 | **Mandarin Chinese** *(Core)* | `zh-CN` / `cmn-CN` | **Supported** *(offline downloadable)* | **Supported** *(Standard, WaveNet, Chirp 3 HD, Gemini-TTS)* | `cmn-CN-Wavenet-A`, `cmn-CN-Chirp3-HD-Aoede` | **Yes** | **`EXPERIMENTAL`** *(course in development)* |

---

## 3. Cloud Cost Estimates (Optional — Disabled by Default)
- **Default cost:** **$0.00/month** (Google Cloud TTS is off by default; Android Google TTS and offline packs are completely free).
- **Hobby usage with proxy enabled (local MP3 caching + 5,000 chars/day client cap):**
  - Standard / WaveNet: Free up to **4M chars/month**, then $4 / 1M chars.
  - Neural2: Free up to **1M chars/month**, then $16 / 1M chars.
  - Chirp 3 HD: Free up to **1M chars/month**, then $30 / 1M chars.
  - Gemini-TTS (`gemini-2.5-flash-tts`, Preview for `ne-NP`): token-billed (~$0.50–$1.00 / 1M input text tokens + ~$6–$20 / 1M output audio tokens). At 50,000 chars/month cap with aggressive local caching, estimated cost stays under **~$0.75/month**.
