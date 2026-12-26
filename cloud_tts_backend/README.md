# LILON Optional Google Cloud Text-to-Speech Backend Proxy

> **Cost & Security Notice:**
> Google Cloud Text-to-Speech is **disabled by default** inside LILON.
> Never embed Google Cloud service account keys, API keys, or credentials inside the Flutter app or commit them to GitHub.

## Why a Backend Proxy?
1. Keeps Google Cloud IAM credentials strictly server-side (via Application Default Credentials / Cloud Run service account).
2. Enforces strict allowlists (`ne-NP`, `es-US`, `es-ES`, `en-US`, `hi-IN`, `cmn-CN`) so unsupported indigenous Nepal languages are never silently synthesized with a wrong-language voice.
3. Enforces hard server-side daily character budgets (`LILON_TTS_DAILY_CHAR_QUOTA`, default `25,000` chars/day) alongside client-side daily/monthly quotas and local MP3 caching.

## Official Google Cloud Pricing & Free Tier Reference
| Voice Tier | Free Monthly Quota | Price After Free Tier |
| :--- | :--- | :--- |
| Standard / WaveNet | 4,000,000 chars/month | $4.00 / 1M chars |
| Neural2 | 1,000,000 chars/month | $16.00 / 1M chars |
| Chirp 3 HD | 1,000,000 chars/month | $30.00 / 1M chars |
| Gemini-TTS (`gemini-2.5-flash-tts`, `ne-NP` Preview) | Preview token-billed | ~$0.50–$1.00 / 1M input tokens + ~$6–$20 / 1M output audio tokens |

## Local / Cloud Run Setup
```bash
pip install google-auth
export GOOGLE_APPLICATION_CREDENTIALS=/path/to/your-private-sa-key.json
export LILON_PROXY_BEARER_TOKEN="your-random-app-proxy-secret"
export LILON_TTS_DAILY_CHAR_QUOTA=25000
python server.py
```
Then inside **LILON → Profile → Settings → Voice Settings**, enable **Optional Google Cloud TTS**, paste your HTTPS proxy URL, and tap **Test Voice**.
