#!/usr/bin/env python3
"""
LILON Trusted Community Pronunciation Submission Backend (v3.8.0)

Zero Firebase. Zero paid services. Zero GitHub tokens inside the Flutter client.
Deployable on any free-tier host (Render Free Tier, Cloud Run Free Tier, Fly.io).

What it does:
  1. POST /api/v1/auth/verify-invite
     Verifies invite code (`LILON_INVITE_CODES`) and issues signed pseudonymous session token.
  2. POST /api/v1/reservations/claim
     30-min expiring reservations so simultaneous contributors avoid duplicate missing words.
  3. POST /api/v1/submissions
     - Enforces minimum 20 recordings (with <20 remaining verified prompts exception)
     - Validates WAV format, duration, size, silence RMS, clipping, and SHA-256 duplicates
     - PUSHES validated WAV files directly to the corresponding GitHub language repo
       (`siwakotiutsav/lilon-lang-<slug>`) as GitHub Release audio assets (keeping Git history light!)
     - Commits updated `language/pronunciations.json` & `language/contributors.json` via GitHub Contents API
     - Dispatches `language_pack_published` to `siwakotiutsav/lilon-languages` master catalog!
  4. POST /api/v1/reports
     Logs learner pronunciation reports and auto-flags suspicious recordings.
  5. POST /api/v1/admin/withdraw-contributor
     Authenticated via `LILON_ADMIN_SECRET`: withdraws (or restores) ALL recordings by a
     specific contributor name/pseudonym or contributor_id directly on GitHub!
  6. GET  /api/v1/health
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
import urllib.error
import urllib.parse
import urllib.request
import wave
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, Dict, List, Set, Tuple

GITHUB_OWNER = os.environ.get("LILON_GITHUB_OWNER", "siwakotiutsav")
GITHUB_TOKEN = os.environ.get("GITHUB_LILON_CONTRIB_TOKEN", "").strip()
ADMIN_SECRET = os.environ.get("LILON_ADMIN_SECRET", "").strip()
INVITE_CODES: Set[str] = {
    c.strip()
    for c in os.environ.get("LILON_INVITE_CODES", "").split(",")
    if c.strip()
}
SIGNING_SECRET = os.environ.get("LILON_SESSION_SECRET", "dev-change-me-in-prod").encode("utf-8")
STORAGE_DIR = Path(os.environ.get("LILON_PRIVATE_STORAGE_DIR", "./private_submissions")).resolve()
RESERVATION_TTL_SEC = int(os.environ.get("LILON_RESERVATION_TTL_SEC", "1800"))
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

_reservations: Dict[str, Dict[str, Any]] = {}
_reports_by_recording: Dict[str, List[Dict[str, Any]]] = {}


def _prune_expired_reservations() -> None:
    now = time.time()
    for k in [k for k, v in _reservations.items() if v["expires_at"] <= now]:
        _reservations.pop(k, None)


def _issue_session_token(contributor_id: str, pseudonym: str) -> str:
    exp = int(time.time()) + 86400 * 7
    safe_name = base64.urlsafe_b64encode(pseudonym.encode("utf-8")).decode("ascii")
    payload = f"{contributor_id}:{safe_name}:{exp}"
    sig = hmac.new(SIGNING_SECRET, payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return base64.urlsafe_b64encode(f"{payload}:{sig}".encode("utf-8")).decode("ascii")


def _verify_session_token(token: str) -> Tuple[str, str] | None:
    try:
        decoded = base64.urlsafe_b64decode(token.encode("ascii")).decode("utf-8")
        cid, safe_name, exp_str, sig = decoded.split(":")
        if int(exp_str) < int(time.time()):
            return None
        expected = hmac.new(
            SIGNING_SECRET,
            f"{cid}:{safe_name}:{exp_str}".encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return None
        pseudonym = base64.urlsafe_b64decode(safe_name.encode("ascii")).decode("utf-8")
        return cid, pseudonym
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
        "User-Agent": "LILON-Submission-Backend/3.8",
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


def _gh_get_json_file(repo: str, file_path: str) -> Tuple[dict, str]:
    status, data = _gh_request(
        "GET",
        f"https://api.github.com/repos/{GITHUB_OWNER}/{repo}/contents/{file_path}",
    )
    if status != 200:
        raise RuntimeError(f"Failed to read {repo}/{file_path}: HTTP {status}")
    content = base64.b64decode(data["content"]).decode("utf-8")
    return json.loads(content), data["sha"]


def _gh_put_json_file(repo: str, file_path: str, obj: dict, sha: str, message: str) -> None:
    raw = (json.dumps(obj, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    status, data = _gh_request(
        "PUT",
        f"https://api.github.com/repos/{GITHUB_OWNER}/{repo}/contents/{file_path}",
        {
            "message": message,
            "content": base64.b64encode(raw).decode("ascii"),
            "sha": sha,
            "branch": "main",
        },
    )
    if status not in (200, 201):
        raise RuntimeError(f"Failed to update {repo}/{file_path}: HTTP {status} {data}")


def _bump_patch(version: str) -> str:
    parts = [int(x) for x in version.split(".")]
    while len(parts) < 3:
        parts.append(0)
    parts[2] += 1
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def _publish_batch_to_github(
    lang_id: str,
    repo: str,
    batch_id: str,
    contributor_id: str,
    pseudonym: str,
    preferred_mascot_id: str,
    accepted_items: List[Tuple[dict, bytes]],
) -> Dict[str, Any]:
    """
    Uploads validated WAV clips as GitHub Release assets on `siwakotiutsav/lilon-lang-<slug>`,
    commits updated `language/pronunciations.json` and `language/contributors.json` without
    overwriting existing contributors, and notifies `siwakotiutsav/lilon-languages`!
    """
    if not GITHUB_TOKEN:
        return {"pushed_to_github": False, "reason": "GITHUB_LILON_CONTRIB_TOKEN not configured"}

    pron_doc, pron_sha = _gh_get_json_file(repo, "language/pronunciations.json")
    contrib_doc, contrib_sha = _gh_get_json_file(repo, "language/contributors.json")

    new_version = _bump_patch(pron_doc.get("audio_pack_version", "1.0.0"))
    tag_name = f"audio-v{new_version}"

    # 1. Create GitHub Release on target language repo to host audio assets cleanly
    rel_status, rel_data = _gh_request(
        "POST",
        f"https://api.github.com/repos/{GITHUB_OWNER}/{repo}/releases",
        {
            "tag_name": tag_name,
            "target_commitish": "main",
            "name": f"Community Audio v{new_version} ({batch_id})",
            "body": (
                f"Automated validated community pronunciation batch `{batch_id}` "
                f"({len(accepted_items)} recordings, status `COMMUNITY_CONTRIBUTED`, "
                f"contributor `{pseudonym}` / `{contributor_id}`)."
            ),
            "draft": False,
            "prerelease": False,
        },
    )
    if rel_status not in (200, 201):
        raise RuntimeError(f"Failed to create GitHub release on {repo}: HTTP {rel_status} {rel_data}")

    upload_url_template = rel_data["upload_url"].split("{")[0]
    existing_recordings: List[dict] = pron_doc.get("recordings", [])
    existing_ids = {r.get("recording_id") for r in existing_recordings}

    # 2. Upload each validated WAV file as a Release asset (keeps Git history lightweight!)
    uploaded_entries = []
    for meta, wav_bytes in accepted_items:
        filename = f"{meta['recording_id']}.wav"
        asset_url = f"{upload_url_template}?name={urllib.parse.quote(filename)}"
        a_status, a_data = _gh_request("POST", asset_url, wav_bytes, content_type="audio/wav")
        if a_status not in (200, 201):
            raise RuntimeError(f"Failed uploading {filename} to {repo}: HTTP {a_status} {a_data}")

        entry = {
            **meta,
            "contributor_pseudonym": pseudonym,
            "preferred_mascot_id": preferred_mascot_id,
            "download_url": a_data.get("browser_download_url", ""),
            "release_tag": tag_name,
            "withdrawn": False,
        }
        if entry["recording_id"] not in existing_ids:
            existing_recordings.append(entry)
            existing_ids.add(entry["recording_id"])
            uploaded_entries.append(entry)

    # 3. Commit updated pronunciations.json & contributors.json to target language repo
    pron_doc["audio_pack_version"] = new_version
    pron_doc["recordings"] = existing_recordings
    pron_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    _gh_put_json_file(
        repo,
        "language/pronunciations.json",
        pron_doc,
        pron_sha,
        f"feat(audio): publish {len(uploaded_entries)} community recordings ({tag_name})",
    )

    contributors = contrib_doc.get("contributors", [])
    found = False
    for c in contributors:
        if c.get("contributor_id") == contributor_id:
            c["pseudonym"] = pseudonym
            c["preferred_mascot_id"] = preferred_mascot_id
            c["recording_count"] = int(c.get("recording_count", 0)) + len(uploaded_entries)
            c["last_contribution_utc"] = datetime.now(timezone.utc).isoformat()
            found = True
            break
    if not found:
        contributors.append(
            {
                "contributor_id": contributor_id,
                "pseudonym": pseudonym,
                "preferred_mascot_id": preferred_mascot_id,
                "recording_count": len(uploaded_entries),
                "last_contribution_utc": datetime.now(timezone.utc).isoformat(),
            }
        )
    contrib_doc["contributors"] = contributors
    _gh_put_json_file(
        repo,
        "language/contributors.json",
        contrib_doc,
        contrib_sha,
        f"chore(contributors): record {contributor_id} ({len(uploaded_entries)} clips)",
    )

    # 4. Trigger master catalog sync in lilon-languages
    _sync_master_catalog_on_github(repo, lang_id, pron_doc)

    return {
        "pushed_to_github": True,
        "repository": f"{GITHUB_OWNER}/{repo}",
        "release_tag": tag_name,
        "release_url": rel_data.get("html_url", ""),
        "uploaded_count": len(uploaded_entries),
    }


def _sync_master_catalog_on_github(repo: str, lang_id: str, pron_doc: dict) -> None:
    """Computes unique-word coverage and dispatches update to `lilon-languages`."""
    try:
        vocab_doc, _ = _gh_get_json_file(repo, "language/vocabulary.json")
        manifest_doc, _ = _gh_get_json_file(repo, "language/manifest.json")
        lessons_doc, _ = _gh_get_json_file(repo, "language/lessons.json")
    except Exception:
        return

    vocab_items = vocab_doc.get("items", [])
    total_vocab = len({v["word_id"] for v in vocab_items})
    active = [
        r for r in pron_doc.get("recordings", [])
        if r.get("publication_status") in ("COMMUNITY_CONTRIBUTED", "NATIVE_SPEAKER_VERIFIED")
        and not r.get("withdrawn", False)
    ]

    all_unique = set()
    dialect_stats = []
    for d in manifest_doc.get("dialects", []):
        did = d["dialect_id"]
        d_vocab = {v["word_id"] for v in vocab_items if not v.get("dialect") or v.get("dialect") == did}
        d_cov = {r["word_id"] for r in active if r.get("dialect_id") == did and r.get("word_id") in d_vocab}
        all_unique.update(d_cov)
        d_total = len(d_vocab)
        dialect_stats.append(
            {
                "dialect_id": did,
                "name": d["name"],
                "verified_vocabulary_count": d_total,
                "covered_unique_words": len(d_cov),
                "published_recording_count": sum(1 for r in active if r.get("dialect_id") == did),
                "pronunciation_coverage_percent": round((len(d_cov) / d_total) * 100.0, 2) if d_total else 0.0,
            }
        )

    full_repo = f"{GITHUB_OWNER}/{repo}"
    pron_sha = hashlib.sha256(
        (json.dumps(pron_doc, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    ).hexdigest()

    entry = {
        "language_id": lang_id,
        "language_name": manifest_doc["language_name"],
        "native_name": manifest_doc.get("native_name", ""),
        "iso_code": manifest_doc.get("iso_code", ""),
        "repository": full_repo,
        "available_dialects": dialect_stats,
        "latest_content_version": manifest_doc.get("content_version", "1.0.0"),
        "latest_audio_version": pron_doc.get("audio_pack_version", "1.0.0"),
        "vocabulary_count": total_vocab,
        "lesson_count": len(lessons_doc.get("lessons", [])),
        "published_recording_count": len(active),
        "covered_unique_word_count": len(all_unique),
        "pronunciation_coverage_percent": round((len(all_unique) / total_vocab) * 100.0, 2) if total_vocab else 0.0,
        "download": {
            "pronunciations_manifest_url": f"https://raw.githubusercontent.com/{full_repo}/main/language/pronunciations.json",
            "vocabulary_url": f"https://raw.githubusercontent.com/{full_repo}/main/language/vocabulary.json",
            "latest_release_api_url": f"https://api.github.com/repos/{full_repo}/releases/latest",
        },
        "checksums": {
            "pronunciations_json_sha256": pron_sha,
            "audio_pack_zip_sha256": pron_doc.get("pack_zip_sha256", ""),
        },
        "updated_at_utc": datetime.now(timezone.utc).isoformat(),
    }

    _gh_request(
        "POST",
        f"https://api.github.com/repos/{GITHUB_OWNER}/lilon-languages/dispatches",
        {"event_type": "language_pack_published", "client_payload": entry},
    )


def _withdraw_contributor_on_github(
    lang_id: str,
    repo: str,
    contributor_query: str,
    restore: bool = False,
) -> Dict[str, Any]:
    if not GITHUB_TOKEN:
        return {"updated_on_github": False, "reason": "GITHUB_LILON_CONTRIB_TOKEN not configured"}

    pron_doc, pron_sha = _gh_get_json_file(repo, "language/pronunciations.json")
    q = contributor_query.strip().lower()
    withdrawn_ids = set(pron_doc.get("withdrawn_recording_ids", []))
    affected = 0

    for rec in pron_doc.get("recordings", []):
        cid = str(rec.get("contributor_id", "")).lower()
        name = str(rec.get("contributor_pseudonym", "")).lower()
        if q and (cid == q or name == q):
            rec["withdrawn"] = not restore
            rec["publication_status"] = "COMMUNITY_CONTRIBUTED" if restore else "WITHDRAWN"
            rid = rec.get("recording_id", "")
            if restore:
                withdrawn_ids.discard(rid)
            elif rid:
                withdrawn_ids.add(rid)
            affected += 1

    pron_doc["withdrawn_recording_ids"] = sorted(withdrawn_ids)
    pron_doc["audio_pack_version"] = _bump_patch(pron_doc.get("audio_pack_version", "1.0.0"))
    pron_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()

    action_word = "restore" if restore else "withdraw"
    _gh_put_json_file(
        repo,
        "language/pronunciations.json",
        pron_doc,
        pron_sha,
        f"chore(moderation): {action_word} {affected} recordings for contributor '{contributor_query}'",
    )
    _sync_master_catalog_on_github(repo, lang_id, pron_doc)
    return {
        "updated_on_github": True,
        "repository": f"{GITHUB_OWNER}/{repo}",
        "action": action_word,
        "affected_recordings": affected,
        "new_audio_pack_version": pron_doc["audio_pack_version"],
    }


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

    def _auth_contributor(self) -> Tuple[str, str] | None:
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
                    "github_push_configured": bool(GITHUB_TOKEN),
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
            cid = "contrib_" + hashlib.sha256(f"{code}:{alias}".encode("utf-8")).hexdigest()[:12]
            token = _issue_session_token(cid, alias)
            self._send_json(
                200,
                {
                    "contributor_id": cid,
                    "pseudonym": alias,
                    "session_token": token,
                },
            )
            return

        if self.path == "/api/v1/reservations/claim":
            auth = self._auth_contributor()
            if not auth:
                self._send_json(401, {"error": "unauthorized"})
                return
            cid, _ = auth
            body = self._read_json(16384)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            _prune_expired_reservations()
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            word_ids = [str(w) for w in body.get("word_ids", [])][:50]
            expires = time.time() + RESERVATION_TTL_SEC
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
            auth = self._auth_contributor()
            if not auth:
                self._send_json(401, {"error": "unauthorized"})
                return
            cid, pseudonym = auth
            body = self._read_json()
            if not body:
                self._send_json(400, {"error": "invalid_payload"})
                return
            lang_id = str(body.get("language_id", "")).strip()
            dialect_id = str(body.get("dialect_id", "")).strip()
            preferred_mascot = str(body.get("preferred_mascot_id", "parrot")).strip() or "parrot"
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

            accepted_items: List[Tuple[dict, bytes]] = []
            rejected = []
            seen_hashes: Set[str] = set()
            for rec in recordings:
                wid = str(rec.get("word_id", "")).strip()
                item_type = str(rec.get("item_type", "vocabulary")).strip()
                text = str(rec.get("text", "")).strip()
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
                meta = {
                    "recording_id": rec_id,
                    "contributor_id": cid,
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
                    "submitted_at_utc": datetime.now(timezone.utc).isoformat(),
                }
                accepted_items.append((meta, raw))

            if len(accepted_items) < required_min:
                self._send_json(
                    422,
                    {
                        "error": "too_few_valid_recordings",
                        "accepted_count": len(accepted_items),
                        "required": required_min,
                        "rejected": rejected,
                    },
                )
                return

            try:
                gh_result = _publish_batch_to_github(
                    lang_id=lang_id,
                    repo=LANG_TO_REPO[lang_id],
                    batch_id=batch_id,
                    contributor_id=cid,
                    pseudonym=pseudonym,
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
                    "github": gh_result,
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

        if self.path == "/api/v1/admin/withdraw-contributor":
            auth_hdr = self.headers.get("X-Admin-Secret", "")
            if not ADMIN_SECRET or not hmac.compare_digest(auth_hdr, ADMIN_SECRET):
                self._send_json(403, {"error": "admin_secret_required"})
                return
            body = self._read_json(4096)
            if not body:
                self._send_json(400, {"error": "invalid_json"})
                return
            lang_id = str(body.get("language_id", "")).strip()
            contributor_query = str(body.get("contributor", "")).strip()
            restore = bool(body.get("restore", False))
            if lang_id not in LANG_TO_REPO or not contributor_query:
                self._send_json(400, {"error": "language_id_and_contributor_required"})
                return
            try:
                res = _withdraw_contributor_on_github(
                    lang_id=lang_id,
                    repo=LANG_TO_REPO[lang_id],
                    contributor_query=contributor_query,
                    restore=restore,
                )
                self._send_json(200, res)
            except Exception as exc:
                self._send_json(502, {"error": "github_withdraw_failed", "message": str(exc)})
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
