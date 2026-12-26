#!/usr/bin/env python3
"""
LILON Secure Google Cloud Text-to-Speech Backend Proxy (Optional, Hobby-Budget Safe)

SECURITY & POLICY:
- Runs strictly server-side (e.g. Cloud Run or local self-hosted server).
- NEVER embeds Google Cloud service account keys or credentials inside the Flutter app.
- Uses Google Application Default Credentials (`GOOGLE_APPLICATION_CREDENTIALS` or IAM)
  or an explicit server-side OAuth access token obtained via `google-auth`.
- Strictly validates requested `language_code` and `voice_name` against officially
  supported Google Cloud TTS voices (NEVER substitutes Hindi for Nepali or Nepali for Tamang).
- Enforces hard daily character quotas to prevent accidental billing spikes.
- Sends zero personal user information to Google Cloud.

Endpoints:
  GET  /api/v1/tts/health
  GET  /api/v1/tts/voices?languageCode=ne-NP
  POST /api/v1/tts/synthesize
"""

from __future__ import annotations

import json
import os
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from typing import Dict, Tuple

GOOGLE_TTS_BASE = "https://texttospeech.googleapis.com/v1"

# Strict allowlist of officially supported LILON language codes & voices
ALLOWED_VOICES: Dict[str, Dict[str, dict]] = {
    "ne-NP": {
        "Kore": {"model_name": "gemini-2.5-flash-tts", "tier": "gemini_tts"},
        "Puck": {"model_name": "gemini-2.5-flash-tts", "tier": "gemini_tts"},
        "Aoede": {"model_name": "gemini-2.5-flash-tts", "tier": "gemini_tts"},
    },
    "es-US": {
        "es-US-Neural2-A": {"model_name": None, "tier": "neural2"},
        "es-US-Neural2-B": {"model_name": None, "tier": "neural2"},
        "es-US-Chirp3-HD-Aoede": {"model_name": None, "tier": "chirp3_hd"},
    },
    "es-ES": {
        "es-ES-Neural2-A": {"model_name": None, "tier": "neural2"},
        "es-ES-Neural2-B": {"model_name": None, "tier": "neural2"},
        "es-ES-Chirp3-HD-Aoede": {"model_name": None, "tier": "chirp3_hd"},
    },
    "en-US": {
        "en-US-Neural2-F": {"model_name": None, "tier": "neural2"},
        "en-US-Neural2-D": {"model_name": None, "tier": "neural2"},
        "en-US-Chirp3-HD-Aoede": {"model_name": None, "tier": "chirp3_hd"},
    },
    "hi-IN": {
        "hi-IN-Neural2-A": {"model_name": None, "tier": "neural2"},
        "hi-IN-Neural2-B": {"model_name": None, "tier": "neural2"},
        "hi-IN-Chirp3-HD-Aoede": {"model_name": None, "tier": "chirp3_hd"},
    },
    "cmn-CN": {
        "cmn-CN-Wavenet-A": {"model_name": None, "tier": "wavenet"},
        "cmn-CN-Wavenet-B": {"model_name": None, "tier": "wavenet"},
        "cmn-CN-Chirp3-HD-Aoede": {"model_name": None, "tier": "chirp3_hd"},
    },
}

MAX_TEXT_CHARS = int(os.environ.get("LILON_TTS_MAX_CHARS_PER_REQ", "280"))
DAILY_SERVER_CHAR_QUOTA = int(os.environ.get("LILON_TTS_DAILY_CHAR_QUOTA", "25000"))
PROXY_BEARER_TOKEN = os.environ.get("LILON_PROXY_BEARER_TOKEN", "").strip()

_quota_state = {"day": "", "chars": 0}


def _today_utc() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


def _check_and_reserve_quota(chars: int) -> Tuple[bool, int]:
    today = _today_utc()
    if _quota_state["day"] != today:
        _quota_state["day"] = today
        _quota_state["chars"] = 0
    if _quota_state["chars"] + chars > DAILY_SERVER_CHAR_QUOTA:
        return False, _quota_state["chars"]
    _quota_state["chars"] += chars
    return True, _quota_state["chars"]


def _get_google_access_token() -> str:
    """Obtains a short-lived Google Cloud OAuth2 token via google-auth ADC."""
    try:
        import google.auth
        import google.auth.transport.requests

        creds, _ = google.auth.default(
            scopes=["https://www.googleapis.com/auth/cloud-platform"]
        )
        creds.refresh(google.auth.transport.requests.Request())
        return creds.token
    except Exception as exc:
        raise RuntimeError(
            "Server-side Google Cloud credentials are not configured. "
            "Set GOOGLE_APPLICATION_CREDENTIALS or deploy on Cloud Run with a "
            "service account having roles/cloudtexttospeech.user."
        ) from exc


def _call_google_synthesize(
    language_code: str,
    voice_name: str,
    model_name: str | None,
    text: str,
    speaking_rate: float,
    audio_encoding: str,
) -> dict:
    token = _get_google_access_token()
    voice_payload: dict = {
        "languageCode": language_code,
        "name": voice_name,
    }
    if model_name:
        voice_payload["modelName"] = model_name

    body = {
        "input": {"text": text},
        "voice": voice_payload,
        "audioConfig": {
            "audioEncoding": audio_encoding,
            "speakingRate": max(0.75, min(1.25, speaking_rate)),
        },
    }
    req = urllib.request.Request(
        f"{GOOGLE_TTS_BASE}/text:synthesize",
        data=json.dumps(body).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json; charset=utf-8",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode("utf-8"))


class LilonCloudTtsHandler(BaseHTTPRequestHandler):
    def _send_json(self, code: int, payload: dict) -> None:
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _authorized(self) -> bool:
        if not PROXY_BEARER_TOKEN:
            return True
        auth = self.headers.get("Authorization", "")
        return auth == f"Bearer {PROXY_BEARER_TOKEN}"

    def do_GET(self) -> None:
        if self.path.startswith("/api/v1/tts/health"):
            self._send_json(
                200,
                {
                    "status": "ok",
                    "daily_chars_used": _quota_state["chars"],
                    "daily_char_quota": DAILY_SERVER_CHAR_QUOTA,
                    "supported_locales": sorted(ALLOWED_VOICES.keys()),
                },
            )
            return

        if self.path.startswith("/api/v1/tts/voices"):
            if not self._authorized():
                self._send_json(401, {"error": "unauthorized"})
                return
            self._send_json(200, {"voices_by_locale": ALLOWED_VOICES})
            return

        self._send_json(404, {"error": "not_found"})

    def do_POST(self) -> None:
        if self.path != "/api/v1/tts/synthesize":
            self._send_json(404, {"error": "not_found"})
            return

        if not self._authorized():
            self._send_json(401, {"error": "unauthorized"})
            return

        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0 or length > 8192:
            self._send_json(400, {"error": "invalid_payload_size"})
            return

        try:
            body = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            self._send_json(400, {"error": "invalid_json"})
            return

        language_code = str(body.get("language_code", "")).strip()
        voice_name = str(body.get("voice_name", "")).strip()
        text = str(body.get("text", "")).strip()
        speaking_rate = float(body.get("speaking_rate", 1.0))
        audio_encoding = str(body.get("audio_encoding", "MP3")).upper()
        if audio_encoding not in ("MP3", "LINEAR16", "OGG_OPUS"):
            audio_encoding = "MP3"

        if language_code not in ALLOWED_VOICES:
            self._send_json(
                400,
                {
                    "error": "unsupported_language",
                    "message": (
                        f"Locale '{language_code}' is not in LILON's officially "
                        "supported Google Cloud TTS allowlist."
                    ),
                },
            )
            return

        locale_voices = ALLOWED_VOICES[language_code]
        if voice_name not in locale_voices:
            self._send_json(
                400,
                {
                    "error": "unsupported_voice",
                    "allowed_voices": sorted(locale_voices.keys()),
                },
            )
            return

        if not text or len(text) > MAX_TEXT_CHARS:
            self._send_json(
                400,
                {"error": "invalid_text_length", "max_chars": MAX_TEXT_CHARS},
            )
            return

        ok, used = _check_and_reserve_quota(len(text))
        if not ok:
            self._send_json(
                429,
                {
                    "error": "daily_quota_exceeded",
                    "daily_chars_used": used,
                    "daily_char_quota": DAILY_SERVER_CHAR_QUOTA,
                },
            )
            return

        voice_meta = locale_voices[voice_name]
        try:
            google_resp = _call_google_synthesize(
                language_code=language_code,
                voice_name=voice_name,
                model_name=voice_meta["model_name"],
                text=text,
                speaking_rate=speaking_rate,
                audio_encoding=audio_encoding,
            )
            self._send_json(
                200,
                {
                    "audioContent": google_resp.get("audioContent", ""),
                    "language_code": language_code,
                    "voice_name": voice_name,
                    "tier": voice_meta["tier"],
                    "timestamp": int(time.time()),
                },
            )
        except urllib.error.HTTPError as err:
            self._send_json(
                502,
                {"error": "upstream_google_error", "status": err.code},
            )
        except Exception as exc:
            self._send_json(500, {"error": "server_error", "message": str(exc)})


def main() -> None:
    port = int(os.environ.get("PORT", "8080"))
    server = HTTPServer(("0.0.0.0", port), LilonCloudTtsHandler)
    print(f"LILON Google Cloud TTS Proxy listening on 0.0.0.0:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
