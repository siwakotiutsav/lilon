#!/usr/bin/env python3
"""
LILON Simplified Single-Repository Community Pronunciation Backend (v3.9.0)

Zero Firebase. Zero paid services. Zero GitHub tokens inside the Flutter app.
Publishes validated community recordings directly to the single repository:
  `siwakotiutsav/lilon`
  - Raw audio files -> GitHub Releases (`audio-<lang>-vX.Y.Z`) keeping Git history lightweight
  - Public metadata -> `language_packs/<folder>/pronunciations.json` & `language_packs/catalog.json`
  - Contributor emails -> stored STRICTLY in private local storage (`private_contributors.json`),
    NEVER committed to GitHub or published in audio manifests!

Endpoints:
  GET  /api/v1/health
  POST /api/v1/contributors/register   (Name + private Email + Language + Dialect -> LILON-Name + internal ID)
  POST /api/v1/submissions             (>=20 validated WAVs, or <20 remaining exception -> publishes to siwakotiutsav/lilon)
  POST /api/v1/reports                 (Learner pronunciation error reporting & safe flagging)
  POST /api/v1/admin/withdraw-contributor (Admin moderation: withdraw/restore contributor recordings on GitHub)
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import io
import json
import math
import os
import re
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import wave
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, Dict, List, Set, Tuple

# Reuse deterministic diversity pruning engine from tool/prune_community_voices.py
# when available; otherwise fall back cleanly to an identical built-in 3M/3F/2C/1O
# pruner so standalone deployments (Render rootDir / Docker) remain 100% functional.
_TOOL_DIR = (Path(__file__).resolve().parent.parent / "tool")
if _TOOL_DIR.exists() and str(_TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOL_DIR))
try:
    from prune_community_voices import prune_recordings_list
except Exception:
    def _fallback_bucket(raw_cat: str | None) -> str:
        norm = (raw_cat or "other").strip().lower()
        if norm in ("male", "female"):
            return norm
        if norm in ("child", "child_male", "child_female"):
            return "child"
        return "other"

    def prune_recordings_list(recordings: List[dict], bucket_caps=None):
        caps = {"male": 3, "female": 3, "child": 2, "other": 1}
        if bucket_caps is not None:
            caps.update(bucket_caps)
        groups: Dict[Tuple[str, str], List[dict]] = {}
        inactive: List[dict] = []
        for rec in recordings:
            st = str(rec.get("publication_status", "")).upper()
            active = st in ("COMMUNITY_CONTRIBUTED", "COMMUNITY_CREATED", "NATIVE_SPEAKER_VERIFIED")
            if not active or rec.get("withdrawn", False) or rec.get("flagged", False):
                inactive.append(rec)
                continue
            groups.setdefault((str(rec.get("dialect_id", "")), str(rec.get("word_id", ""))), []).append(rec)
        kept: List[dict] = list(inactive)
        pruned: List[dict] = []
        for group in groups.values():
            by_bucket: Dict[str, List[dict]] = {}
            for rec in group:
                by_bucket.setdefault(_fallback_bucket(rec.get("voice_category")), []).append(rec)
            g_kept: List[dict] = []
            g_pruned: List[dict] = []
            for bucket, items in by_bucket.items():
                ordered = sorted(
                    items,
                    key=lambda r: (
                        -(int(r.get("net_score", int(r.get("upvotes", 0)) - int(r.get("downvotes", 0))))),
                        -int(r.get("upvotes", 0)),
                        str(r.get("recording_id", "")),
                    ),
                )
                cap = caps.get(bucket, 1)
                g_kept.extend(ordered[:cap])
                g_pruned.extend(ordered[cap:])
            if not g_kept and g_pruned:
                g_kept.append(g_pruned.pop(0))
            kept.extend(g_kept)
            pruned.extend(g_pruned)
        return kept, pruned

GITHUB_REPO = os.environ.get("LILON_GITHUB_REPO", "siwakotiutsav/lilon")
GITHUB_TOKEN = os.environ.get("GITHUB_LILON_CONTRIB_TOKEN", "").strip()
ADMIN_SECRET = os.environ.get("LILON_ADMIN_SECRET", "").strip()
SIGNING_SECRET = os.environ.get("LILON_SESSION_SECRET", "dev-change-me-in-prod").encode("utf-8")
STORAGE_DIR = Path(os.environ.get("LILON_PRIVATE_STORAGE_DIR", "./private_submissions")).resolve()
MIN_BATCH_SIZE = 20
AUTO_FLAG_REPORT_THRESHOLD = 2
CONSENSUS_MIN_VOTES = 3
CONSENSUS_MAX_DISAPPROVAL_RATIO = 0.60

# CRITICAL SAFETY CONSTRAINT (v4.0.0): Strictly locked complete courses
LOCKED_COMPLETE_LANGUAGES = {
    "es", "es-mx", "es-es", "spanish",
    "ne", "ne-np", "nepali",
    "nepal_bhasa", "nepal-bhasa", "new", "new_kathmandu_patan", "newari",
    "tamang", "tdg", "tamang_western",
    "maithili", "mai", "mai_nepal_standard",
    "tharu", "tkt", "tharu_kathoriya",
}

LANG_TO_FOLDER = {
    "ne": "nepali",
    "tamang": "tamang",
    "nepal_bhasa": "nepal_bhasa",
    "maithili": "maithili",
    "bhojpuri": "bhojpuri",
    "awadhi": "awadhi",
    "tharu": "tharu",
    "limbu": "limbu",
    "gurung": "gurung",
    "magar": "magar",
    "sherpa": "sherpa",
    "doteli": "doteli",
    "santali": "santali",
    "rajbanshi": "rajbanshi",
    "bantawa": "bantawa",
    "sunuwar": "sunuwar",
    "chepang": "chepang",
    "dhimal": "dhimal",
    "thakali": "thakali",
    "sanskrit": "sanskrit",
}

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_reports_by_recording: Dict[str, List[Dict[str, Any]]] = {}
_feedback_by_entry: Dict[str, Dict[str, Any]] = {}


def _required_min_batch_size(remaining_uncovered: int) -> int:
    """Requires >= MIN_BATCH_SIZE (20), or remaining_uncovered when < 20 remain.
    Any count >= required_min (20, 21, 27, 35, ...) is accepted with NO +20 step lock!"""
    return MIN_BATCH_SIZE if remaining_uncovered >= MIN_BATCH_SIZE else max(1, remaining_uncovered)


def validate_batch_count(recording_count: int, remaining_uncovered: int) -> Tuple[bool, int]:
    required_min = _required_min_batch_size(remaining_uncovered)
    return (recording_count >= required_min and recording_count > 0), required_min


def _is_locked_complete_language(*values: str) -> bool:
    for v in values:
        norm = re.sub(r"[^a-z0-9]+", "_", (v or "").strip().lower()).strip("_")
        raw = (v or "").strip().lower()
        if raw in LOCKED_COMPLETE_LANGUAGES or norm in LOCKED_COMPLETE_LANGUAGES:
            return True
    return False


def _evaluate_consensus_state(entry: Dict[str, Any], competing: List[Dict[str, Any]]) -> Dict[str, Any]:
    up = int(entry.get("upvotes", 0))
    down = int(entry.get("downvotes", 0))
    net = up - down
    total = up + down
    ratio = (down / total) if total > 0 else 0.0
    better = [
        c for c in competing
        if c.get("entry_id") != entry.get("entry_id")
        and (int(c.get("upvotes", 0)) + int(c.get("downvotes", 0))) >= CONSENSUS_MIN_VOTES
        and (int(c.get("upvotes", 0)) - int(c.get("downvotes", 0))) > net
    ]
    if better:
        better.sort(key=lambda c: (int(c.get("upvotes", 0)) - int(c.get("downvotes", 0)), int(c.get("upvotes", 0))), reverse=True)
        return {"needs_replacement": True, "promoted_entry_id": better[0].get("entry_id")}
    if total >= CONSENSUS_MIN_VOTES and ratio > CONSENSUS_MAX_DISAPPROVAL_RATIO:
        return {"needs_replacement": True, "promoted_entry_id": None}
    return {"needs_replacement": False, "promoted_entry_id": None}


def _format_display_id(name: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9]+", "", name.strip()) or "Contributor"
    return f"LILON-{cleaned[:24]}"


def _issue_session_token(internal_id: str, display_id: str) -> str:
    exp = int(time.time()) + 86400 * 30
    safe_disp = base64.urlsafe_b64encode(display_id.encode("utf-8")).decode("ascii")
    payload = f"{internal_id}:{safe_disp}:{exp}"
    sig = hmac.new(SIGNING_SECRET, payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return base64.urlsafe_b64encode(f"{payload}:{sig}".encode("utf-8")).decode("ascii")


def _verify_session_token(token: str) -> Tuple[str, str] | None:
    try:
        decoded = base64.urlsafe_b64decode(token.encode("ascii")).decode("utf-8")
        internal_id, safe_disp, exp_str, sig = decoded.split(":")
        if int(exp_str) < int(time.time()):
            return None
        expected = hmac.new(
            SIGNING_SECRET,
            f"{internal_id}:{safe_disp}:{exp_str}".encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return None
        display_id = base64.urlsafe_b64decode(safe_disp.encode("ascii")).decode("utf-8")
        return internal_id, display_id
    except Exception:
        return None


def _store_private_contributor_record(
    internal_id: str, display_id: str, name: str, email: str, language_id: str, dialect_id: str
) -> None:
    """Stores contributor email STRICTLY in private server disk (NEVER pushed to GitHub)."""
    STORAGE_DIR.mkdir(parents=True, exist_ok=True)
    pfile = STORAGE_DIR / "private_contributors.json"
    records = json.loads(pfile.read_text(encoding="utf-8")) if pfile.exists() else {}
    records[internal_id] = {
        "internal_id": internal_id,
        "display_id": display_id,
        "name": name,
        "email": email,
        "language_id": language_id,
        "dialect_id": dialect_id,
        "registered_at_utc": datetime.now(timezone.utc).isoformat(),
    }
    pfile.write_text(json.dumps(records, indent=2, ensure_ascii=False), encoding="utf-8")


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


def _gh_request(
    method: str,
    url: str,
    body: bytes | dict | None = None,
    content_type: str = "application/json",
) -> Tuple[int, dict]:
    headers = {
        "Authorization": f"Bearer {GITHUB_TOKEN}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "LILON-SingleRepo-Backend/3.9",
    }
    data = None
    if isinstance(body, dict):
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
        headers["Content-Type"] = "application/json; charset=utf-8"
    elif isinstance(body, (bytes, bytearray)):
        data = bytes(body)
        headers["Content-Type"] = content_type

    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw.strip() else {})
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8", errors="ignore")
        try:
            parsed = json.loads(raw) if raw.strip() else {"error": raw}
        except Exception:
            parsed = {"error": raw}
        return err.code, parsed


def _gh_get_json_file(file_path: str) -> Tuple[dict, str]:
    status, data = _gh_request(
        "GET",
        f"https://api.github.com/repos/{GITHUB_REPO}/contents/{file_path}",
    )
    if status != 200:
        raise RuntimeError(f"Failed to read {GITHUB_REPO}/{file_path}: HTTP {status}")
    content = base64.b64decode(data["content"]).decode("utf-8")
    return json.loads(content), data["sha"]


def _gh_put_json_file(file_path: str, obj: dict, sha: str, message: str) -> None:
    raw = (json.dumps(obj, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    status, data = _gh_request(
        "PUT",
        f"https://api.github.com/repos/{GITHUB_REPO}/contents/{file_path}",
        {
            "message": message,
            "content": base64.b64encode(raw).decode("ascii"),
            "sha": sha,
            "branch": "main",
        },
    )
    if status not in (200, 201):
        raise RuntimeError(f"Failed to update {GITHUB_REPO}/{file_path}: HTTP {status} {data}")


def _bump_patch(version: str) -> str:
    parts = [int(x) for x in version.split(".")]
    while len(parts) < 3:
        parts.append(0)
    parts[2] += 1
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def _publish_batch_to_main_repo(
    lang_id: str,
    folder: str,
    batch_id: str,
    internal_id: str,
    display_id: str,
    preferred_mascot_id: str,
    accepted_items: List[Tuple[dict, bytes]],
) -> Dict[str, Any]:
    if not GITHUB_TOKEN:
        return {"pushed_to_github": False, "reason": "GITHUB_LILON_CONTRIB_TOKEN not configured"}

    pron_path = f"language_packs/{folder}/pronunciations.json"
    pron_doc, pron_sha = _gh_get_json_file(pron_path)
    new_version = _bump_patch(pron_doc.get("audio_pack_version", "1.0.0"))
    tag_name = f"audio-{folder}-v{new_version}"

    # 1. Host raw WAV files in a GitHub Release on siwakotiutsav/lilon (zero Git bloat!)
    rel_status, rel_data = _gh_request(
        "POST",
        f"https://api.github.com/repos/{GITHUB_REPO}/releases",
        {
            "tag_name": tag_name,
            "target_commitish": "main",
            "name": f"Community Audio ({folder} v{new_version})",
            "body": (
                f"Validated community pronunciation batch `{batch_id}` ({len(accepted_items)} clips, "
                f"`COMMUNITY_CONTRIBUTED`, contributor `{display_id}`). No email addresses included."
            ),
            "draft": False,
            "prerelease": False,
            "make_latest": "false",
        },
    )
    if rel_status not in (200, 201):
        raise RuntimeError(f"Failed to create release on {GITHUB_REPO}: HTTP {rel_status} {rel_data}")

    upload_url_template = rel_data["upload_url"].split("{")[0]
    existing_recordings: List[dict] = pron_doc.get("recordings", [])
    existing_ids = {r.get("recording_id") for r in existing_recordings}

    uploaded_count = 0
    for meta, wav_bytes in accepted_items:
        filename = f"{meta['recording_id']}.wav"
        asset_url = f"{upload_url_template}?name={urllib.parse.quote(filename)}"
        a_status, a_data = _gh_request("POST", asset_url, wav_bytes, content_type="audio/wav")
        if a_status not in (200, 201):
            raise RuntimeError(f"Failed uploading {filename}: HTTP {a_status} {a_data}")

        # Explicitly omit private email from public manifest!
        entry = {
            **meta,
            "contributor_id": internal_id,
            "contributor_pseudonym": display_id,
            "preferred_mascot_id": preferred_mascot_id,
            "download_url": a_data.get("browser_download_url", ""),
            "release_tag": tag_name,
            "withdrawn": False,
        }
        if entry["recording_id"] not in existing_ids:
            existing_recordings.append(entry)
            existing_ids.add(entry["recording_id"])
            uploaded_count += 1

    # Apply v4.0.0 diversity voice caps (Top 3 male, Top 3 female, Top 2 child, Top 1 other)
    kept_recordings, pruned_recordings = prune_recordings_list(existing_recordings)

    pron_doc["audio_pack_version"] = new_version
    pron_doc["recordings"] = kept_recordings
    pron_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    _gh_put_json_file(
        pron_path,
        pron_doc,
        pron_sha,
        f"feat(audio): publish {uploaded_count} {folder} community recordings ({tag_name}, pruned {len(pruned_recordings)})",
    )

    # 2. Update language_packs/catalog.json inside the same single repo!
    _update_single_repo_catalog(lang_id, folder, pron_doc)

    return {
        "pushed_to_github": True,
        "repository": GITHUB_REPO,
        "release_tag": tag_name,
        "uploaded_count": uploaded_count,
        "pruned_count": len(pruned_recordings),
    }


def _update_single_repo_catalog(lang_id: str, folder: str, pron_doc: dict) -> None:
    try:
        cat_doc, cat_sha = _gh_get_json_file("language_packs/catalog.json")
    except Exception:
        return

    active = [
        r for r in pron_doc.get("recordings", [])
        if r.get("publication_status") in ("COMMUNITY_CONTRIBUTED", "NATIVE_SPEAKER_VERIFIED")
        and not r.get("withdrawn", False)
    ]
    unique_words = {r.get("word_id") for r in active if r.get("word_id")}
    pron_sha = hashlib.sha256(
        (json.dumps(pron_doc, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    ).hexdigest()

    for entry in cat_doc.get("languages", []):
        if entry.get("language_id") == lang_id:
            total_v = int(entry.get("vocabulary_count", 0))
            entry["latest_audio_version"] = pron_doc.get("audio_pack_version", "1.0.0")
            entry["published_recording_count"] = len(active)
            entry["covered_unique_word_count"] = len(unique_words)
            entry["pronunciation_coverage_percent"] = (
                round((len(unique_words) / total_v) * 100.0, 2) if total_v else 0.0
            )
            entry.setdefault("checksums", {})["pronunciations_json_sha256"] = pron_sha
            entry["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
            break

    cat_doc["catalog_version"] = int(cat_doc.get("catalog_version", 2)) + 1
    cat_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    _gh_put_json_file(
        "language_packs/catalog.json",
        cat_doc,
        cat_sha,
        f"chore(catalog): sync {folder} community audio v{pron_doc.get('audio_pack_version')}",
    )


class SimplifiedSubmissionHandler(BaseHTTPRequestHandler):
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

    def _auth_contributor(self) -> Tuple[str, str] | None:
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            return None
        return _verify_session_token(auth[7:].strip())

    def do_GET(self) -> None:
        if self.path == "/api/v1/health":
            self._send_json(
                200,
                {
                    "status": "ok",
                    "architecture": "single_repository",
                    "repository": GITHUB_REPO,
                    "min_batch_size": MIN_BATCH_SIZE,
                    "github_push_configured": bool(GITHUB_TOKEN),
                },
            )
            return
        self._send_json(404, {"error": "not_found"})

    def do_POST(self) -> None:
        if self.path == "/api/v1/contributors/register":
            body = self._read_json(4096)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            name = str(body.get("name", "")).strip()
            email = str(body.get("email", "")).strip().lower()
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            if len(name) < 2:
                self._send_json(400, {"error": "valid_name_required"})
                return
            if not EMAIL_RE.match(email):
                self._send_json(400, {"error": "valid_email_required"})
                return
            display_id = _format_display_id(name)
            internal_id = "contrib_" + hashlib.sha256(f"{email}:{name}".encode("utf-8")).hexdigest()[:12]
            _store_private_contributor_record(internal_id, display_id, name, email, lang_id, dialect_id)
            token = _issue_session_token(internal_id, display_id)
            self._send_json(
                200,
                {
                    "contributor_id": internal_id,
                    "display_id": display_id,
                    "session_token": token,
                    "privacy_notice": "Your email is kept private and is never published to GitHub or audio manifests.",
                },
            )
            return

        if self.path == "/api/v1/submissions":
            auth = self._auth_contributor()
            if not auth:
                self._send_json(401, {"error": "unauthorized"})
                return
            internal_id, display_id = auth
            body = self._read_json()
            if not body:
                self._send_json(400, {"error": "invalid_payload"})
                return
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            preferred_mascot = str(body.get("preferred_mascot_id", "parrot")).strip() or "parrot"
            voice_category = str(body.get("voice_category", "other")).strip().lower() or "other"
            remaining_uncovered = int(body.get("remaining_uncovered_count", MIN_BATCH_SIZE))
            consent = body.get("consent", {})
            recordings = body.get("recordings", [])

            if lang_id not in LANG_TO_FOLDER:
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

            ok_count, required_min = validate_batch_count(len(recordings), remaining_uncovered)
            if not ok_count:
                self._send_json(400, {"error": "minimum_recordings_not_met", "required": required_min})
                return

            batch_id = f"batch_{lang_id}_{int(time.time())}_{internal_id[-6:]}"
            batch_dir = STORAGE_DIR / lang_id / batch_id
            batch_dir.mkdir(parents=True, exist_ok=True)

            accepted_items: List[Tuple[dict, bytes]] = []
            rejected = []
            seen_hashes: Set[str] = set()
            for rec in recordings:
                wid = str(rec.get("word_id", "")).strip()
                item_type = str(rec.get("item_type", "vocabulary")).strip()
                text = str(rec.get("text", "")).strip()
                try:
                    raw = base64.b64decode(str(rec.get("audio_base64", "")))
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
                rec_id = f"{lang_id}_{dialect_id}_{wid}_{internal_id[-6:]}_{check['sha256'][:6]}"
                (batch_dir / f"{rec_id}.wav").write_bytes(raw)
                meta = {
                    "recording_id": rec_id,
                    "language_id": lang_id,
                    "dialect_id": dialect_id,
                    "word_id": wid,
                    "item_type": item_type,
                    "text": text,
                    "sha256": check["sha256"],
                    "duration_sec": check["duration_sec"],
                    "size_bytes": check["size_bytes"],
                    "validation_status": "TECHNICAL_PASS",
                    "publication_status": "COMMUNITY_CONTRIBUTED",
                    "voice_category": voice_category,
                    "origin": "community_created",
                    "upvotes": 0,
                    "downvotes": 0,
                    "net_score": 0,
                    "submitted_at_utc": datetime.now(timezone.utc).isoformat(),
                }
                accepted_items.append((meta, raw))

            if len(accepted_items) < required_min:
                self._send_json(422, {"error": "too_few_valid_recordings", "accepted_count": len(accepted_items)})
                return

            try:
                gh_res = _publish_batch_to_main_repo(
                    lang_id=lang_id,
                    folder=LANG_TO_FOLDER[lang_id],
                    batch_id=batch_id,
                    internal_id=internal_id,
                    display_id=display_id,
                    preferred_mascot_id=preferred_mascot,
                    accepted_items=accepted_items,
                )
            except Exception as exc:
                self._send_json(502, {"error": "github_publish_failed", "message": str(exc)})
                return

            self._send_json(
                200,
                {
                    "batch_id": batch_id,
                    "accepted_count": len(accepted_items),
                    "rejected_count": len(rejected),
                    "publication_status": "COMMUNITY_CONTRIBUTED",
                    "github": gh_res,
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
            if not rec_id or not reason:
                self._send_json(400, {"error": "invalid_report"})
                return
            lst = _reports_by_recording.setdefault(rec_id, [])
            lst.append({"reason": reason, "reported_at_utc": datetime.now(timezone.utc).isoformat()})
            self._send_json(
                200,
                {
                    "recording_id": rec_id,
                    "report_count": len(lst),
                    "flagged_for_review": len(lst) >= AUTO_FLAG_REPORT_THRESHOLD or reason == "offensive_content",
                },
            )
            return

        if self.path == "/api/v1/feedback":
            body = self._read_json(4096)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            entry_id = str(body.get("entry_id", "")).strip()
            vote = str(body.get("vote", "")).strip().lower()
            vocab_id = str(body.get("vocab_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            if not entry_id or vote not in ("up", "down"):
                self._send_json(400, {"error": "binary_vote_up_or_down_required"})
                return
            rec = _feedback_by_entry.setdefault(
                entry_id,
                {
                    "entry_id": entry_id,
                    "vocab_id": vocab_id,
                    "dialect_id": dialect_id,
                    "upvotes": 0,
                    "downvotes": 0,
                },
            )
            if vote == "up":
                rec["upvotes"] += 1
            else:
                rec["downvotes"] += 1
            rec["net_score"] = rec["upvotes"] - rec["downvotes"]
            competing = [
                v for v in _feedback_by_entry.values()
                if v.get("vocab_id") == vocab_id and v.get("dialect_id") == dialect_id
            ]
            consensus = _evaluate_consensus_state(rec, competing)
            self._send_json(200, {**rec, **consensus})
            return

        if self.path == "/api/v1/community-courses":
            auth = self._auth_contributor()
            if not auth:
                self._send_json(401, {"error": "unauthorized"})
                return
            body = self._read_json(8 * 1024 * 1024)
            if not body:
                self._send_json(400, {"error": "invalid_payload"})
                return
            target = body.get("target_language", {})
            lang_id = str(target.get("language_id", "")).strip()
            dialect_id = str(target.get("dialect_id", "")).strip()
            lang_name = str(target.get("name", "")).strip()
            iso = str(target.get("iso_639_3", "")).strip()
            if _is_locked_complete_language(lang_id, dialect_id, lang_name, iso):
                self._send_json(
                    403,
                    {"error": "locked_complete_course", "message": "Existing complete courses cannot be modified."},
                )
                return
            consent = body.get("consent", {})
            if not (consent.get("public_playback") and consent.get("no_ai_training_acknowledged")):
                self._send_json(400, {"error": "consent_required"})
                return
            out_dir = STORAGE_DIR / "community_courses" / re.sub(r"[^a-z0-9_]+", "_", lang_id.lower())
            out_dir.mkdir(parents=True, exist_ok=True)
            (out_dir / "pack_submission.json").write_text(
                json.dumps(
                    {
                        "origin": "community_created",
                        "status": "COMMUNITY_CREATED",
                        "verification_status": "PENDING_REVIEW",
                        "target_language": target,
                        "pack_payload": body.get("pack_payload", {}),
                        "submitted_at_utc": datetime.now(timezone.utc).isoformat(),
                    },
                    indent=2,
                    ensure_ascii=False,
                ),
                encoding="utf-8",
            )
            self._send_json(200, {"accepted": True, "origin": "community_created", "status": "COMMUNITY_CREATED"})
            return

        if self.path == "/api/v1/admin/withdraw-contributor":
            auth_hdr = self.headers.get("X-Admin-Secret", "")
            if not ADMIN_SECRET or not hmac.compare_digest(auth_hdr, ADMIN_SECRET):
                self._send_json(403, {"error": "admin_secret_required"})
                return
            body = self._read_json(4096) or {}
            lang_id = str(body.get("language_id", "")).strip()
            query = str(body.get("contributor", "")).strip().lower()
            restore = bool(body.get("restore", False))
            if lang_id not in LANG_TO_FOLDER or not query:
                self._send_json(400, {"error": "language_id_and_contributor_required"})
                return
            folder = LANG_TO_FOLDER[lang_id]
            pron_path = f"language_packs/{folder}/pronunciations.json"
            pron_doc, pron_sha = _gh_get_json_file(pron_path)
            affected = 0
            for rec in pron_doc.get("recordings", []):
                cid = str(rec.get("contributor_id", "")).lower()
                disp = str(rec.get("contributor_pseudonym", "")).lower()
                if cid == query or disp == query:
                    rec["withdrawn"] = not restore
                    rec["publication_status"] = "COMMUNITY_CONTRIBUTED" if restore else "WITHDRAWN"
                    affected += 1
            pron_doc["audio_pack_version"] = _bump_patch(pron_doc.get("audio_pack_version", "1.0.0"))
            pron_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
            _gh_put_json_file(
                pron_path,
                pron_doc,
                pron_sha,
                f"chore(moderation): {'restore' if restore else 'withdraw'} {affected} recordings for {query}",
            )
            _update_single_repo_catalog(lang_id, folder, pron_doc)
            self._send_json(200, {"updated_on_github": True, "affected_recordings": affected})
            return

        self._send_json(404, {"error": "not_found"})


def run_self_test() -> None:
    # 1. Verify flexible 20+ submission acceptance (20, 21, 27 accepted; 19 blocked when >=20 remain)
    assert validate_batch_count(19, 50) == (False, 20)
    assert validate_batch_count(20, 50) == (True, 20)
    assert validate_batch_count(21, 50) == (True, 20)
    assert validate_batch_count(27, 50) == (True, 20)
    # 2. Verify <20 remaining exception
    assert validate_batch_count(8, 8) == (True, 8)
    assert validate_batch_count(7, 8) == (False, 8)
    # 3. Verify 6-course lock
    for locked in ("es", "ne", "nepal_bhasa", "tamang", "maithili", "tharu"):
        assert _is_locked_complete_language(locked), f"{locked} must be locked"
    assert not _is_locked_complete_language("bhojpuri")
    print("server.py self-test PASSED (flexible 20/21/27 batch acceptance + 6-course lock)")


def main() -> None:
    if "--self-test" in sys.argv:
        run_self_test()
        return
    port = int(os.environ.get("PORT", "8090"))
    STORAGE_DIR.mkdir(parents=True, exist_ok=True)
    server = HTTPServer(("0.0.0.0", port), SimplifiedSubmissionHandler)
    print(f"LILON Simplified Single-Repo Backend listening on 0.0.0.0:{port} -> {GITHUB_REPO}")
    server.serve_forever()


if __name__ == "__main__":
    main()
