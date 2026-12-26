#!/usr/bin/env python3
"""
LILON Trusted Community Pronunciation Submission Backend (Sections 4, 9, 11, 12, 22, 23)

Zero Firebase. Zero paid services. Zero GitHub tokens inside the Flutter client.
Deployable on any free-tier container host (Cloud Run free tier, Fly.io, Render, or self-hosted).

Capabilities:
  POST /api/v1/auth/verify-invite     - Verifies contributor invite code; issues HMAC session token + pseudonymous contributor_id
  POST /api/v1/reservations/claim     - Temporarily reserves missing word_ids (30 min TTL) so simultaneous contributors avoid duplicates
  POST /api/v1/reservations/release   - Releases held reservations early
  POST /api/v1/submissions            - Validates >=20 recordings (or <20 remaining exception), consent, WAV acoustics & SHA-256; triggers GitHub publish workflow
  POST /api/v1/reports                - Records learner error reports; auto-flags suspicious recordings without deleting on a single report
  GET  /api/v1/health                 - Service health & active reservation summary
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import io
import json
import math
import os
import struct
import time
import urllib.request
import wave
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, Dict, List, Set

GITHUB_OWNER = os.environ.get("LILON_GITHUB_OWNER", "siwakotiutsav")
GITHUB_TOKEN = os.environ.get("GITHUB_LILON_CONTRIB_TOKEN", "").strip()
INVITE_CODES: Set[str] = {
    c.strip()
    for c in os.environ.get("LILON_INVITE_CODES", "").split(",")
    if c.strip()
}
SIGNING_SECRET = os.environ.get("LILON_SESSION_SECRET", "dev-change-me-in-prod").encode("utf-8")
STORAGE_DIR = Path(os.environ.get("LILON_PRIVATE_STORAGE_DIR", "./private_submissions")).resolve()
RESERVATION_TTL_SEC = int(os.environ.get("LILON_RESERVATION_TTL_SEC", "1800"))  # 30 minutes
MIN_BATCH_SIZE = 20
AUTO_FLAG_REPORT_THRESHOLD = 2

LANG_TO_REPO = {
    "ne": "lilon-lang-nepali",
    "tamang": "lilon-lang-tamang",
    "nepal_bhasa": "lilon-lang-nepal-bhasa",
    "maithili": "lilon-lang-maithili",
    "bhojpuri": "lilon-lang-bhojpuri",
    "awadhi": "lilon-lang-awadhi",
    "tharu": "lilon-lang-tharu",
    "limbu": "lilon-lang-limbu",
    "gurung": "lilon-lang-gurung",
    "magar": "lilon-lang-magar",
    "sherpa": "lilon-lang-sherpa",
    "doteli": "lilon-lang-doteli",
    "santali": "lilon-lang-santali",
    "rajbanshi": "lilon-lang-rajbanshi",
    "bantawa": "lilon-lang-bantawa",
    "sunuwar": "lilon-lang-sunuwar",
    "chepang": "lilon-lang-chepang",
    "dhimal": "lilon-lang-dhimal",
    "thakali": "lilon-lang-thakali",
    "sanskrit": "lilon-lang-sanskrit",
}

# In-memory expiring reservations: key = (language_id, dialect_id, word_id) -> {"contributor_id", "expires_at"}
_reservations: Dict[str, Dict[str, Any]] = {}
_reports_by_recording: Dict[str, List[Dict[str, Any]]] = {}


def _prune_expired_reservations() -> None:
    now = time.time()
    expired = [k for k, v in _reservations.items() if v["expires_at"] <= now]
    for k in expired:
        _reservations.pop(k, None)


def _issue_session_token(contributor_id: str) -> str:
    exp = int(time.time()) + 86400 * 7
    payload = f"{contributor_id}:{exp}"
    sig = hmac.new(SIGNING_SECRET, payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return base64.urlsafe_b64encode(f"{payload}:{sig}".encode("utf-8")).decode("ascii")


def _verify_session_token(token: str) -> str | None:
    try:
        decoded = base64.urlsafe_b64decode(token.encode("ascii")).decode("utf-8")
        contributor_id, exp_str, sig = decoded.split(":")
        if int(exp_str) < int(time.time()):
            return None
        expected = hmac.new(
            SIGNING_SECRET,
            f"{contributor_id}:{exp_str}".encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return None
        return contributor_id
    except Exception:
        return None


def _validate_wav_bytes(wav_bytes: bytes) -> Dict[str, Any]:
    size = len(wav_bytes)
    if size < 1024 or size > 2 * 1024 * 1024:
        return {"ok": False, "error": f"file_size_out_of_range ({size} bytes)"}
    try:
        with wave.open(io.BytesIO(wav_bytes), "rb") as wf:
            ch = wf.getnchannels()
            sw = wf.getsampwidth()
            sr = wf.getframerate()
            nf = wf.getnframes()
            raw = wf.readframes(nf)
    except Exception as exc:
        return {"ok": False, "error": f"invalid_wav ({exc})"}

    if ch not in (1, 2) or sw != 2 or sr < 16000 or sr > 48000:
        return {"ok": False, "error": f"unsupported_pcm_params (ch={ch}, sw={sw}, sr={sr})"}

    duration = nf / float(sr)
    if duration < 0.25 or duration > 15.0:
        return {"ok": False, "error": f"duration_out_of_range ({duration:.2f}s)"}

    samples = struct.unpack(f"<{len(raw) // 2}h", raw)
    mono = (
        [(samples[i] + samples[i + 1]) / 65536.0 for i in range(0, len(samples) - 1, 2)]
        if ch == 2
        else [s / 32768.0 for s in samples]
    )
    rms = math.sqrt(sum(x * x for x in mono) / max(1, len(mono)))
    if rms < 0.008:
        return {"ok": False, "error": f"silence_detected (rms={rms:.4f})"}

    clip_ratio = sum(1 for x in mono if abs(x) >= 0.995) / max(1, len(mono))
    if clip_ratio > 0.05:
        return {"ok": False, "error": f"excessive_clipping ({clip_ratio * 100:.1f}%)"}

    return {
        "ok": True,
        "duration_sec": round(duration, 3),
        "size_bytes": size,
        "rms": round(rms, 4),
        "clipping_ratio": round(clip_ratio, 4),
        "sha256": hashlib.sha256(wav_bytes).hexdigest(),
    }


def _trigger_github_publish_dispatch(repo: str, batch_id: str) -> bool:
    if not GITHUB_TOKEN:
        return False
    req = urllib.request.Request(
        f"https://api.github.com/repos/{GITHUB_OWNER}/{repo}/dispatches",
        data=json.dumps(
            {
                "event_type": "publish_audio_pack",
                "client_payload": {"batch_id": batch_id},
            }
        ).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {GITHUB_TOKEN}",
            "Accept": "application/vnd.github+json",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            return resp.status in (200, 204)
    except Exception:
        return False


class CommunitySubmissionHandler(BaseHTTPRequestHandler):
    def _send_json(self, status: int, data: dict) -> None:
        raw = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _read_json(self, max_bytes: int = 45 * 1024 * 1024) -> dict | None:
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0 or length > max_bytes:
            return None
        try:
            return json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            return None

    def _auth_contributor(self) -> str | None:
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            return None
        return _verify_session_token(auth[7:].strip())

    def do_GET(self) -> None:
        if self.path == "/api/v1/health":
            _prune_expired_reservations()
            self._send_json(
                200,
                {
                    "status": "ok",
                    "active_reservations": len(_reservations),
                    "min_batch_size": MIN_BATCH_SIZE,
                    "github_dispatch_configured": bool(GITHUB_TOKEN),
                },
            )
            return
        self._send_json(404, {"error": "not_found"})

    def do_POST(self) -> None:
        if self.path == "/api/v1/auth/verify-invite":
            body = self._read_json(4096)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            code = str(body.get("invite_code", "")).strip()
            alias = str(body.get("pseudonym", "")).strip() or "Community Contributor"
            if not INVITE_CODES or code not in INVITE_CODES:
                self._send_json(403, {"error": "invalid_invite_code"})
                return
            # Deterministic pseudonymous ID without storing real names or emails
            cid = "contrib_" + hashlib.sha256(f"{code}:{alias}".encode("utf-8")).hexdigest()[:12]
            token = _issue_session_token(cid)
            self._send_json(
                200,
                {
                    "contributor_id": cid,
                    "pseudonym": alias,
                    "session_token": token,
                    "policy_notice": (
                        "Recordings are published as COMMUNITY_CONTRIBUTED for offline learning "
                        "and are NEVER used for AI voice training."
                    ),
                },
            )
            return

        if self.path == "/api/v1/reservations/claim":
            cid = self._auth_contributor()
            if not cid:
                self._send_json(401, {"error": "unauthorized"})
                return
            body = self._read_json(16384)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            _prune_expired_reservations()
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            word_ids = [str(w) for w in body.get("word_ids", [])][:50]
            now = time.time()
            expires = now + RESERVATION_TTL_SEC
            claimed, busy = [], []
            for wid in word_ids:
                key = f"{lang_id}|{dialect_id}|{wid}"
                cur = _reservations.get(key)
                if cur and cur["contributor_id"] != cid:
                    busy.append(wid)
                else:
                    _reservations[key] = {"contributor_id": cid, "expires_at": expires}
                    claimed.append(wid)
            self._send_json(
                200,
                {
                    "claimed_word_ids": claimed,
                    "already_reserved_word_ids": busy,
                    "expires_at_epoch": int(expires),
                },
            )
            return

        if self.path == "/api/v1/submissions":
            cid = self._auth_contributor()
            if not cid:
                self._send_json(401, {"error": "unauthorized"})
                return
            body = self._read_json()
            if not body:
                self._send_json(400, {"error": "invalid_payload"})
                return
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            remaining_uncovered = int(body.get("remaining_uncovered_count", MIN_BATCH_SIZE))
            consent = body.get("consent", {})
            recordings = body.get("recordings", [])

            if lang_id not in LANG_TO_REPO:
                self._send_json(400, {"error": "unknown_language_id"})
                return
            if not (
                consent.get("public_playback")
                and consent.get("pack_redistribution")
                and consent.get("offline_download")
                and consent.get("no_ai_training_acknowledged")
            ):
                self._send_json(400, {"error": "consent_required"})
                return

            required_min = MIN_BATCH_SIZE if remaining_uncovered >= MIN_BATCH_SIZE else max(1, remaining_uncovered)
            if len(recordings) < required_min:
                self._send_json(
                    400,
                    {
                        "error": "minimum_recordings_not_met",
                        "required": required_min,
                        "received": len(recordings),
                    },
                )
                return

            batch_id = f"batch_{lang_id}_{int(time.time())}_{cid[-6:]}"
            batch_dir = STORAGE_DIR / lang_id / batch_id
            batch_dir.mkdir(parents=True, exist_ok=True)

            accepted, rejected = [], []
            seen_hashes: Set[str] = set()
            for rec in recordings:
                wid = str(rec.get("word_id", "")).strip()
                b64 = str(rec.get("audio_base64", ""))
                try:
                    raw = base64.b64decode(b64)
                except Exception:
                    rejected.append({"word_id": wid, "error": "invalid_base64"})
                    continue
                check = _validate_wav_bytes(raw)
                if not check["ok"]:
                    rejected.append({"word_id": wid, "error": check["error"]})
                    continue
                if check["sha256"] in seen_hashes:
                    rejected.append({"word_id": wid, "error": "duplicate_audio_in_batch"})
                    continue
                seen_hashes.add(check["sha256"])
                rec_id = f"{lang_id}_{dialect_id}_{wid}_{cid[-6:]}_{check['sha256'][:6]}"
                (batch_dir / f"{rec_id}.wav").write_bytes(raw)
                accepted.append(
                    {
                        "recording_id": rec_id,
                        "contributor_id": cid,
                        "language_id": lang_id,
                        "dialect_id": dialect_id,
                        "word_id": wid,
                        "sha256": check["sha256"],
                        "duration_sec": check["duration_sec"],
                        "size_bytes": check["size_bytes"],
                        "validation_status": "TECHNICAL_PASS",
                        "publication_status": "COMMUNITY_CONTRIBUTED",
                        "submitted_at_utc": datetime.now(timezone.utc).isoformat(),
                    }
                )

            if len(accepted) < required_min:
                self._send_json(
                    422,
                    {
                        "error": "too_few_valid_recordings",
                        "accepted_count": len(accepted),
                        "required": required_min,
                        "rejected": rejected,
                    },
                )
                return

            (batch_dir / "batch_manifest.json").write_text(
                json.dumps(
                    {
                        "batch_id": batch_id,
                        "contributor_id": cid,
                        "language_id": lang_id,
                        "dialect_id": dialect_id,
                        "consent": consent,
                        "accepted": accepted,
                        "rejected": rejected,
                    },
                    indent=2,
                    ensure_ascii=False,
                ),
                encoding="utf-8",
            )
            dispatched = _trigger_github_publish_dispatch(LANG_TO_REPO[lang_id], batch_id)
            self._send_json(
                200,
                {
                    "batch_id": batch_id,
                    "accepted_count": len(accepted),
                    "rejected_count": len(rejected),
                    "publication_status": "COMMUNITY_CONTRIBUTED",
                    "github_workflow_dispatched": dispatched,
                    "rejected": rejected,
                },
            )
            return

        if self.path == "/api/v1/reports":
            body = self._read_json(4096)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            rec_id = str(body.get("recording_id", "")).strip()
            reason = str(body.get("reason", "")).strip()
            if not rec_id or reason not in (
                "incorrect_pronunciation",
                "wrong_dialect",
                "wrong_word_association",
                "poor_audio_quality",
                "offensive_content",
            ):
                self._send_json(400, {"error": "invalid_report"})
                return
            lst = _reports_by_recording.setdefault(rec_id, [])
            lst.append(
                {
                    "reason": reason,
                    "notes": str(body.get("notes", ""))[:300],
                    "reported_at_utc": datetime.now(timezone.utc).isoformat(),
                }
            )
            # Never permanently delete based on a single report; auto-flag at threshold or offensive flag
            auto_flagged = len(lst) >= AUTO_FLAG_REPORT_THRESHOLD or reason == "offensive_content"
            self._send_json(
                200,
                {
                    "recording_id": rec_id,
                    "report_count": len(lst),
                    "flagged_for_review": auto_flagged,
                    "deleted": False,
                },
            )
            return

        self._send_json(404, {"error": "not_found"})


def main() -> None:
    port = int(os.environ.get("PORT", "8090"))
    STORAGE_DIR.mkdir(parents=True, exist_ok=True)
    server = HTTPServer(("0.0.0.0", port), CommunitySubmissionHandler)
    print(f"LILON Community Submission Backend listening on 0.0.0.0:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
