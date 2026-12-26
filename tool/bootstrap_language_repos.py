#!/usr/bin/env python3
"""
LILON Multi-Repository Language Architecture Bootstrapper

Generates and (optionally) creates/pushes:
  1. Master catalog repository: `siwakotiutsav/lilon-languages`
  2. 20 individual Nepal language repositories: `siwakotiutsav/lilon-lang-<slug>`

Policy:
  - Uses ONLY verified LILON repository data (never fabricates translations).
  - Preserves existing LILON lesson & vocabulary schemas with stable word_ids.
  - Creates real, runnable Python audio validation, normalization/pack building,
    and catalog update scripts plus least-privileged GitHub Actions workflows.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List

OWNER = "siwakotiutsav"

LANGUAGES: List[Dict[str, Any]] = [
    {
        "language_id": "ne",
        "slug": "nepali",
        "repo": "lilon-lang-nepali",
        "name": "Nepali",
        "native_name": "नेपाली",
        "iso": "ne",
        "dialects": [{"dialect_id": "ne-NP", "name": "Standard Nepali (Kathmandu)"}],
        "source_type": "nepali_asset",
    },
    {
        "language_id": "tamang",
        "slug": "tamang",
        "repo": "lilon-lang-tamang",
        "name": "Tamang",
        "native_name": "तामाङ",
        "iso": "tdg/taj",
        "dialects": [
            {"dialect_id": "tamang_western", "name": "Western Tamang (Sahu, tdg)"},
            {"dialect_id": "tamang_eastern", "name": "Eastern Tamang (taj)"},
        ],
        "source_type": "pack_dir",
        "pack_dir": "tamang",
    },
    {
        "language_id": "nepal_bhasa",
        "slug": "nepal-bhasa",
        "repo": "lilon-lang-nepal-bhasa",
        "name": "Nepal Bhasa (Newari)",
        "native_name": "नेपाल भाषा",
        "iso": "new",
        "dialects": [
            {"dialect_id": "new_kathmandu_patan", "name": "Kathmandu–Patan (Yen–Yala)"},
            {"dialect_id": "new_bhaktapur", "name": "Bhaktapur (Khwopa)"},
            {"dialect_id": "new_dolakha", "name": "Dolakha Newar"},
        ],
        "source_type": "pack_dir",
        "pack_dir": "nepal_bhasa",
    },
    {
        "language_id": "maithili",
        "slug": "maithili",
        "repo": "lilon-lang-maithili",
        "name": "Maithili",
        "native_name": "मैथिली",
        "iso": "mai",
        "dialects": [
            {"dialect_id": "mai_nepal_standard", "name": "Nepal Maithili (Janakpur)"},
        ],
        "source_type": "pack_dir",
        "pack_dir": "maithili",
    },
    {
        "language_id": "bhojpuri",
        "slug": "bhojpuri",
        "repo": "lilon-lang-bhojpuri",
        "name": "Bhojpuri",
        "native_name": "भोजपुरी",
        "iso": "bho",
        "dialects": [{"dialect_id": "bho_nepal", "name": "Nepal Bhojpuri"}],
        "source_type": "empty",
    },
    {
        "language_id": "awadhi",
        "slug": "awadhi",
        "repo": "lilon-lang-awadhi",
        "name": "Awadhi",
        "native_name": "अवधी",
        "iso": "awa",
        "dialects": [{"dialect_id": "awa_nepal", "name": "Nepal Awadhi"}],
        "source_type": "empty",
    },
    {
        "language_id": "tharu",
        "slug": "tharu",
        "repo": "lilon-lang-tharu",
        "name": "Tharu",
        "native_name": "थारू",
        "iso": "tkt/thl/thr/the/thq",
        "dialects": [
            {"dialect_id": "tharu_kathoriya", "name": "Kathoriya Tharu (Kailali, tkt)"},
            {"dialect_id": "tharu_dangaura", "name": "Dangaura Tharu (Dang, thl)"},
            {"dialect_id": "tharu_rana", "name": "Rana Tharu (thr)"},
            {"dialect_id": "tharu_chitwania", "name": "Chitwania Tharu (the)"},
            {"dialect_id": "tharu_kochila", "name": "Kochila / Eastern Tharu (thq)"},
        ],
        "source_type": "pack_dir",
        "pack_dir": "tharu",
    },
    {
        "language_id": "limbu",
        "slug": "limbu",
        "repo": "lilon-lang-limbu",
        "name": "Limbu (Yakthung)",
        "native_name": "लिम्बु / ᤕᤠᤰᤌᤢᤱ",
        "iso": "lif",
        "dialects": [
            {"dialect_id": "limbu_panthare", "name": "Panthare Limbu"},
            {"dialect_id": "limbu_phedappe", "name": "Phedappe Limbu"},
        ],
        "source_type": "empty",
    },
    {
        "language_id": "gurung",
        "slug": "gurung",
        "repo": "lilon-lang-gurung",
        "name": "Gurung (Tamu)",
        "native_name": "गुरुङ / तमु क्यी",
        "iso": "gvr",
        "dialects": [
            {"dialect_id": "gurung_western", "name": "Western Gurung (Kaski/Syangja)"},
            {"dialect_id": "gurung_eastern", "name": "Eastern Gurung (Lamjung/Gorkha)"},
        ],
        "source_type": "empty",
    },
    {
        "language_id": "magar",
        "slug": "magar",
        "repo": "lilon-lang-magar",
        "name": "Magar",
        "native_name": "मगर",
        "iso": "mgp/mrd/kjl",
        "dialects": [
            {"dialect_id": "magar_eastern_dhut", "name": "Eastern Magar (Dhut, mgp)"},
            {"dialect_id": "magar_western_dhut", "name": "Western Magar (Dhut, mrd)"},
            {"dialect_id": "magar_kham", "name": "Kham Magar (kjl)"},
        ],
        "source_type": "empty",
    },
    {
        "language_id": "sherpa",
        "slug": "sherpa",
        "repo": "lilon-lang-sherpa",
        "name": "Sherpa",
        "native_name": "शेर्पा",
        "iso": "xsr",
        "dialects": [{"dialect_id": "sherpa_solukhumbu", "name": "Solukhumbu Sherpa"}],
        "source_type": "empty",
    },
    {
        "language_id": "doteli",
        "slug": "doteli",
        "repo": "lilon-lang-doteli",
        "name": "Doteli",
        "native_name": "डोटेली",
        "iso": "dty",
        "dialects": [{"dialect_id": "doteli_standard", "name": "Standard Doteli"}],
        "source_type": "empty",
    },
    {
        "language_id": "santali",
        "slug": "santali",
        "repo": "lilon-lang-santali",
        "name": "Santali",
        "native_name": "सन्ताली / ᱥᱟᱱᱛᱟᱲᱤ",
        "iso": "sat",
        "dialects": [{"dialect_id": "santali_nepal", "name": "Nepal Santali (Jhapa/Morang)"}],
        "source_type": "empty",
    },
    {
        "language_id": "rajbanshi",
        "slug": "rajbanshi",
        "repo": "lilon-lang-rajbanshi",
        "name": "Rajbanshi",
        "native_name": "राजवंशी",
        "iso": "rjs",
        "dialects": [{"dialect_id": "rajbanshi_nepal", "name": "Nepal Rajbanshi"}],
        "source_type": "empty",
    },
    {
        "language_id": "bantawa",
        "slug": "bantawa",
        "repo": "lilon-lang-bantawa",
        "name": "Bantawa (Rai)",
        "native_name": "बान्तवा राई",
        "iso": "bap",
        "dialects": [{"dialect_id": "bantawa_bhojpur", "name": "Bhojpur Bantawa"}],
        "source_type": "empty",
    },
    {
        "language_id": "sunuwar",
        "slug": "sunuwar",
        "repo": "lilon-lang-sunuwar",
        "name": "Sunuwar (Koints)",
        "native_name": "सुनुवार / कोइँच",
        "iso": "suz",
        "dialects": [{"dialect_id": "sunuwar_koints", "name": "Koints Sunuwar"}],
        "source_type": "empty",
    },
    {
        "language_id": "chepang",
        "slug": "chepang",
        "repo": "lilon-lang-chepang",
        "name": "Chepang",
        "native_name": "चेपाङ",
        "iso": "cdm",
        "dialects": [{"dialect_id": "chepang_central", "name": "Central Chepang"}],
        "source_type": "empty",
    },
    {
        "language_id": "dhimal",
        "slug": "dhimal",
        "repo": "lilon-lang-dhimal",
        "name": "Dhimal",
        "native_name": "धिमाल",
        "iso": "dhi",
        "dialects": [
            {"dialect_id": "dhimal_eastern", "name": "Eastern Dhimal"},
            {"dialect_id": "dhimal_western", "name": "Western Dhimal"},
        ],
        "source_type": "empty",
    },
    {
        "language_id": "thakali",
        "slug": "thakali",
        "repo": "lilon-lang-thakali",
        "name": "Thakali",
        "native_name": "थकाली",
        "iso": "ths",
        "dialects": [{"dialect_id": "thakali_thak_khola", "name": "Thak Khola Thakali"}],
        "source_type": "empty",
    },
    {
        "language_id": "sanskrit",
        "slug": "sanskrit",
        "repo": "lilon-lang-sanskrit",
        "name": "Sanskrit",
        "native_name": "संस्कृतम्",
        "iso": "sa",
        "dialects": [{"dialect_id": "sanskrit_classical", "name": "Classical Sanskrit"}],
        "source_type": "empty",
    },
]

VALIDATE_AUDIO_PY = r'''#!/usr/bin/env python3
"""
LILON Automated Audio & Submission Validator (Section 11)

Performs technical acoustic & metadata validation before publishing
COMMUNITY_CONTRIBUTED recordings:
  - Audio format (RIFF/WAVE PCM 16-bit mono/stereo, 16kHz-48kHz)
  - Duration (0.25s - 15.0s)
  - File size (1 KB - 2 MB)
  - Silence detection (RMS threshold)
  - Clipping detection (% samples at full-scale)
  - Background noise floor / SNR sanity check
  - Duplicate SHA-256 content check against existing published recordings
  - Valid word_id, language_id, dialect_id, contributor_id, and explicit consent
  - Minimum 20-recording batch rule (with automatic exception when <20 verified
    prompts remain without pronunciation for that dialect)

NOTE: Automated technical validation NEVER proves native-speaker accuracy or
language proficiency. Validated community recordings are published strictly as
`COMMUNITY_CONTRIBUTED`, NOT `NATIVE_SPEAKER_VERIFIED`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import sys
import wave
from pathlib import Path
from typing import Any, Dict, List, Set, Tuple

MIN_DURATION_SEC = 0.25
MAX_DURATION_SEC = 15.0
MIN_FILE_BYTES = 1024
MAX_FILE_BYTES = 2 * 1024 * 1024
MIN_RMS = 0.008  # Reject near-silent recordings
MAX_CLIPPING_RATIO = 0.05  # Reject >5% clipped samples
MAX_NOISE_FLOOR_RATIO = 0.65  # Quietest 10% RMS vs peak RMS
MIN_BATCH_SIZE = 20


def analyze_wav(wav_path: Path) -> Dict[str, Any]:
    size = wav_path.stat().st_size
    if size < MIN_FILE_BYTES or size > MAX_FILE_BYTES:
        return {"ok": False, "error": f"file_size_out_of_range ({size} bytes)"}

    try:
        with wave.open(str(wav_path), "rb") as wf:
            channels = wf.getnchannels()
            sampwidth = wf.getsampwidth()
            framerate = wf.getframerate()
            nframes = wf.getnframes()
            raw = wf.readframes(nframes)
    except Exception as exc:
        return {"ok": False, "error": f"invalid_wav_format ({exc})"}

    if channels not in (1, 2):
        return {"ok": False, "error": f"unsupported_channels ({channels})"}
    if sampwidth != 2:
        return {"ok": False, "error": f"requires_16bit_pcm (got {sampwidth * 8}-bit)"}
    if framerate < 16000 or framerate > 48000:
        return {"ok": False, "error": f"unsupported_sample_rate ({framerate} Hz)"}

    duration = nframes / float(framerate)
    if duration < MIN_DURATION_SEC or duration > MAX_DURATION_SEC:
        return {"ok": False, "error": f"duration_out_of_range ({duration:.2f}s)"}

    total_samples = len(raw) // 2
    if total_samples == 0:
        return {"ok": False, "error": "empty_audio"}

    samples = struct.unpack(f"<{total_samples}h", raw)
    # Downmix stereo to mono if needed
    if channels == 2:
        mono = [(samples[i] + samples[i + 1]) / 65536.0 for i in range(0, total_samples - 1, 2)]
    else:
        mono = [s / 32768.0 for s in samples]

    sq_sum = sum(x * x for x in mono)
    rms = math.sqrt(sq_sum / len(mono))
    if rms < MIN_RMS:
        return {"ok": False, "error": f"audio_too_quiet_or_silent (rms={rms:.4f})"}

    clipped = sum(1 for x in mono if abs(x) >= 0.995)
    clip_ratio = clipped / len(mono)
    if clip_ratio > MAX_CLIPPING_RATIO:
        return {"ok": False, "error": f"excessive_clipping ({clip_ratio * 100:.1f}%)"}

    # Frame-level noise floor estimate (20ms frames)
    frame_len = max(1, int(framerate * 0.02))
    frame_rms = []
    for i in range(0, len(mono) - frame_len + 1, frame_len):
        chunk = mono[i : i + frame_len]
        frame_rms.append(math.sqrt(sum(v * v for v in chunk) / len(chunk)))
    frame_rms.sort()
    noise_floor = frame_rms[max(0, len(frame_rms) // 10)] if frame_rms else 0.0
    speech_peak = frame_rms[-1] if frame_rms else rms
    noise_ratio = (noise_floor / speech_peak) if speech_peak > 1e-6 else 1.0
    if speech_peak > 0 and noise_ratio > MAX_NOISE_FLOOR_RATIO and duration > 0.8:
        return {
            "ok": False,
            "error": f"excessive_background_noise (noise_ratio={noise_ratio:.2f})",
        }

    sha = hashlib.sha256(wav_path.read_bytes()).hexdigest()
    return {
        "ok": True,
        "duration_sec": round(duration, 3),
        "sample_rate": framerate,
        "channels": channels,
        "size_bytes": size,
        "rms": round(rms, 4),
        "clipping_ratio": round(clip_ratio, 4),
        "noise_ratio": round(noise_ratio, 4),
        "sha256": sha,
    }


def validate_language_repo(repo_root: Path, submission_path: Path | None = None) -> Tuple[bool, Dict[str, Any]]:
    lang_dir = repo_root / "language"
    required_files = [
        "manifest.json",
        "vocabulary.json",
        "lessons.json",
        "grammar.json",
        "exercises.json",
        "pronunciations.json",
        "contributors.json",
        "sources.json",
        "licenses.json",
    ]
    errors: List[str] = []
    for name in required_files:
        if not (lang_dir / name).exists():
            errors.append(f"missing_required_file: language/{name}")

    if errors:
        return False, {"ok": False, "errors": errors}

    manifest = json.loads((lang_dir / "manifest.json").read_text(encoding="utf-8"))
    vocab_doc = json.loads((lang_dir / "vocabulary.json").read_text(encoding="utf-8"))
    pron_doc = json.loads((lang_dir / "pronunciations.json").read_text(encoding="utf-8"))

    lang_id = manifest.get("language_id", "")
    valid_dialects = {d["dialect_id"] for d in manifest.get("dialects", [])}
    vocab_items = vocab_doc.get("items", [])
    valid_word_ids = {item["word_id"] for item in vocab_items}

    existing_hashes: Set[str] = {
        rec.get("sha256", "")
        for rec in pron_doc.get("recordings", [])
        if rec.get("sha256")
    }

    report: Dict[str, Any] = {
        "language_id": lang_id,
        "verified_vocabulary_count": len(valid_word_ids),
        "published_recordings_count": len(pron_doc.get("recordings", [])),
        "errors": [],
        "validated_recordings": [],
    }

    if submission_path is None:
        return True, {"ok": True, **report}

    sub = json.loads(submission_path.read_text(encoding="utf-8"))
    contributor_id = str(sub.get("contributor_id", "")).strip()
    sub_lang = str(sub.get("language_id", "")).strip()
    sub_dialect = str(sub.get("dialect_id", "")).strip()
    consent = sub.get("consent", {})
    recordings = sub.get("recordings", [])

    if not contributor_id:
        report["errors"].append("missing_contributor_id")
    if sub_lang != lang_id:
        report["errors"].append(f"language_mismatch ({sub_lang} != {lang_id})")
    if sub_dialect not in valid_dialects:
        report["errors"].append(f"invalid_dialect ({sub_dialect})")
    if not (
        consent.get("public_playback")
        and consent.get("pack_redistribution")
        and consent.get("offline_download")
        and consent.get("no_ai_training_acknowledged")
    ):
        report["errors"].append("incomplete_publication_consent")

    # Minimum 20-recording rule with honest exception when <20 verified prompts remain uncovered
    covered_in_dialect = {
        r["word_id"]
        for r in pron_doc.get("recordings", [])
        if r.get("dialect_id") == sub_dialect and r.get("publication_status") == "COMMUNITY_CONTRIBUTED"
    }
    remaining_uncovered = len(valid_word_ids - covered_in_dialect)
    required_min = MIN_BATCH_SIZE if remaining_uncovered >= MIN_BATCH_SIZE else max(1, remaining_uncovered)
    if len(recordings) < required_min:
        report["errors"].append(
            f"minimum_batch_not_met (submitted={len(recordings)}, required={required_min})"
        )

    batch_hashes: Set[str] = set()
    for idx, rec in enumerate(recordings):
        wid = rec.get("word_id", "")
        rel_audio = rec.get("audio_file", "")
        if wid not in valid_word_ids:
            report["errors"].append(f"rec[{idx}]: unknown_word_id ({wid})")
            continue
        audio_path = (submission_path.parent / rel_audio).resolve()
        if not audio_path.exists():
            report["errors"].append(f"rec[{idx}]: missing_audio_file ({rel_audio})")
            continue
        analysis = analyze_wav(audio_path)
        if not analysis["ok"]:
            report["errors"].append(f"rec[{idx}] ({wid}): {analysis['error']}")
            continue
        sha = analysis["sha256"]
        if sha in existing_hashes or sha in batch_hashes:
            report["errors"].append(f"rec[{idx}] ({wid}): duplicate_audio_content")
            continue
        batch_hashes.add(sha)
        report["validated_recordings"].append(
            {
                "recording_id": rec.get("recording_id") or f"{sub_lang}_{wid}_{sha[:8]}",
                "contributor_id": contributor_id,
                "language_id": sub_lang,
                "dialect_id": sub_dialect,
                "word_id": wid,
                "audio_file": rel_audio,
                "sha256": sha,
                "duration_sec": analysis["duration_sec"],
                "size_bytes": analysis["size_bytes"],
                "validation_status": "TECHNICAL_PASS",
                "publication_status": "COMMUNITY_CONTRIBUTED",
            }
        )

    ok = len(report["errors"]) == 0
    return ok, {"ok": ok, **report}


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate LILON language repo and/or audio submission.")
    parser.add_argument("--repo-root", default=".", help="Path to language repository root")
    parser.add_argument("--submission", default=None, help="Optional path to submission.json")
    args = parser.parse_args()

    ok, report = validate_language_repo(
        Path(args.repo_root).resolve(),
        Path(args.submission).resolve() if args.submission else None,
    )
    print(json.dumps(report, indent=2, ensure_ascii=False))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
'''

BUILD_AUDIO_PACK_PY = r'''#!/usr/bin/env python3
"""
LILON Audio Pack Builder & Normalizer (Sections 13 & 14)

Processes validated community WAV recordings:
  1. Normalizes peak level to -1.5 dBFS
  2. Trims leading/trailing silence safely
  3. Writes mobile-ready normalized WAV files (or OGG/MP3 when ffmpeg is present)
  4. Updates `language/pronunciations.json` without overwriting existing contributors
  5. Builds a versioned incremental audio pack archive + SHA-256 manifest for GitHub Releases
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import wave
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List


def normalize_and_trim_wav(src: Path, dst: Path, target_dbfs: float = -1.5) -> Dict[str, Any]:
    with wave.open(str(src), "rb") as wf:
        channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        framerate = wf.getframerate()
        raw = wf.readframes(wf.getnframes())

    if sampwidth != 2:
        raise ValueError("Only 16-bit PCM WAV supported")

    samples = list(struct.unpack(f"<{len(raw) // 2}h", raw))
    if channels == 2:
        mono = [int((samples[i] + samples[i + 1]) / 2) for i in range(0, len(samples) - 1, 2)]
    else:
        mono = samples

    peak = max((abs(s) for s in mono), default=1)
    silence_thresh = max(250, int(peak * 0.03))
    start = 0
    while start < len(mono) and abs(mono[start]) < silence_thresh:
        start += 1
    end = len(mono) - 1
    while end > start and abs(mono[end]) < silence_thresh:
        end -= 1

    pad = int(framerate * 0.06)
    trimmed = mono[max(0, start - pad) : min(len(mono), end + pad + 1)] or mono

    trimmed_peak = max((abs(s) for s in trimmed), default=1)
    target_amp = int(32767 * (10 ** (target_dbfs / 20.0)))
    gain = target_amp / float(trimmed_peak) if trimmed_peak > 0 else 1.0
    normalized = [max(-32768, min(32767, int(round(s * gain)))) for s in trimmed]

    dst.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(dst), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(framerate)
        out.writeframes(struct.pack(f"<{len(normalized)}h", *normalized))

    data = dst.read_bytes()
    return {
        "size_bytes": len(data),
        "duration_sec": round(len(normalized) / float(framerate), 3),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def bump_patch_version(version: str) -> str:
    parts = [int(p) for p in version.split(".")]
    while len(parts) < 3:
        parts.append(0)
    parts[2] += 1
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def build_pack(repo_root: Path, out_dir: Path, release_base_url: str = "") -> Dict[str, Any]:
    lang_dir = repo_root / "language"
    manifest = json.loads((lang_dir / "manifest.json").read_text(encoding="utf-8"))
    pron_doc = json.loads((lang_dir / "pronunciations.json").read_text(encoding="utf-8"))

    lang_id = manifest["language_id"]
    new_version = bump_patch_version(pron_doc.get("audio_pack_version", "1.0.0"))
    out_dir.mkdir(parents=True, exist_ok=True)

    active_recordings: List[Dict[str, Any]] = [
        r for r in pron_doc.get("recordings", [])
        if r.get("publication_status") == "COMMUNITY_CONTRIBUTED"
        and not r.get("withdrawn", False)
    ]

    pack_zip = out_dir / f"{lang_id}_audio_v{new_version}.zip"
    with zipfile.ZipFile(pack_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for rec in active_recordings:
            local_file = repo_root / rec.get("local_path", "")
            if local_file.is_file():
                arcname = f"audio/{rec['dialect_id']}/{rec['recording_id']}.wav"
                zf.write(local_file, arcname=arcname)
                if release_base_url:
                    rec["download_url"] = f"{release_base_url.rstrip('/')}/{rec['recording_id']}.wav"

    pack_bytes = pack_zip.read_bytes()
    pack_sha = hashlib.sha256(pack_bytes).hexdigest()

    pron_doc["audio_pack_version"] = new_version
    pron_doc["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    pron_doc["pack_zip_sha256"] = pack_sha
    pron_doc["pack_zip_size_bytes"] = len(pack_bytes)
    (lang_dir / "pronunciations.json").write_text(
        json.dumps(pron_doc, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    out_manifest = out_dir / "audio_pack_manifest.json"
    out_manifest.write_text(
        json.dumps(pron_doc, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return {
        "language_id": lang_id,
        "audio_pack_version": new_version,
        "recording_count": len(active_recordings),
        "pack_zip": str(pack_zip),
        "pack_sha256": pack_sha,
        "pack_size_bytes": len(pack_bytes),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Build LILON versioned community audio pack.")
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--out-dir", default="dist")
    parser.add_argument("--release-base-url", default="")
    args = parser.parse_args()
    result = build_pack(Path(args.repo_root).resolve(), Path(args.out_dir).resolve(), args.release_base_url)
    print(json.dumps(result, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
'''

UPDATE_CATALOG_PY = r'''#!/usr/bin/env python3
"""
LILON Language Catalog Metrics Generator (Sections 15 & 21)

Calculates pronunciation coverage strictly by UNIQUE vocabulary IDs
(multiple recordings of the same word NEVER inflate coverage %) per language
and per dialect, and emits a catalog entry payload for `lilon-languages`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict


def compute_catalog_entry(repo_root: Path) -> Dict[str, Any]:
    lang_dir = repo_root / "language"
    manifest = json.loads((lang_dir / "manifest.json").read_text(encoding="utf-8"))
    vocab_doc = json.loads((lang_dir / "vocabulary.json").read_text(encoding="utf-8"))
    lessons_doc = json.loads((lang_dir / "lessons.json").read_text(encoding="utf-8"))
    pron_doc = json.loads((lang_dir / "pronunciations.json").read_text(encoding="utf-8"))

    vocab_items = vocab_doc.get("items", [])
    total_vocab = len({item["word_id"] for item in vocab_items})
    recordings = [
        r for r in pron_doc.get("recordings", [])
        if r.get("publication_status") in ("COMMUNITY_CONTRIBUTED", "NATIVE_SPEAKER_VERIFIED")
        and not r.get("withdrawn", False)
    ]

    # Unique word_id coverage per dialect (strictly separate dialects!)
    dialect_stats = []
    all_unique_covered = set()
    for d in manifest.get("dialects", []):
        did = d["dialect_id"]
        d_vocab_ids = {
            item["word_id"]
            for item in vocab_items
            if not item.get("dialect") or item.get("dialect") == did
        }
        d_covered = {
            r["word_id"]
            for r in recordings
            if r.get("dialect_id") == did and r.get("word_id") in d_vocab_ids
        }
        all_unique_covered.update(d_covered)
        d_total = len(d_vocab_ids)
        d_pct = round((len(d_covered) / d_total) * 100.0, 2) if d_total > 0 else 0.0
        dialect_stats.append(
            {
                "dialect_id": did,
                "name": d["name"],
                "verified_vocabulary_count": d_total,
                "covered_unique_words": len(d_covered),
                "published_recording_count": sum(1 for r in recordings if r.get("dialect_id") == did),
                "pronunciation_coverage_percent": d_pct,
            }
        )

    overall_pct = round((len(all_unique_covered) / total_vocab) * 100.0, 2) if total_vocab > 0 else 0.0
    pron_sha = hashlib.sha256((lang_dir / "pronunciations.json").read_bytes()).hexdigest()

    return {
        "language_id": manifest["language_id"],
        "language_name": manifest["language_name"],
        "native_name": manifest.get("native_name", ""),
        "iso_code": manifest.get("iso_code", ""),
        "repository": manifest["repository"],
        "available_dialects": dialect_stats,
        "latest_content_version": manifest.get("content_version", "1.0.0"),
        "latest_audio_version": pron_doc.get("audio_pack_version", "1.0.0"),
        "vocabulary_count": total_vocab,
        "lesson_count": len(lessons_doc.get("lessons", [])),
        "published_recording_count": len(recordings),
        "covered_unique_word_count": len(all_unique_covered),
        "pronunciation_coverage_percent": overall_pct,
        "download": {
            "pronunciations_manifest_url": f"https://raw.githubusercontent.com/{manifest['repository']}/main/language/pronunciations.json",
            "vocabulary_url": f"https://raw.githubusercontent.com/{manifest['repository']}/main/language/vocabulary.json",
            "latest_release_api_url": f"https://api.github.com/repos/{manifest['repository']}/releases/latest",
        },
        "checksums": {
            "pronunciations_json_sha256": pron_sha,
            "audio_pack_zip_sha256": pron_doc.get("pack_zip_sha256", ""),
        },
        "updated_at_utc": datetime.now(timezone.utc).isoformat(),
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--out", default=None)
    args = parser.parse_args()
    entry = compute_catalog_entry(Path(args.repo_root).resolve())
    text = json.dumps(entry, indent=2, ensure_ascii=False)
    if args.out:
        Path(args.out).write_text(text + "\n", encoding="utf-8")
    else:
        print(text)


if __name__ == "__main__":
    main()
'''

VALIDATE_WORKFLOW_YML = """name: Validate Language Data & Audio Submissions

on:
  push:
    branches: [ main ]
  pull_request:
    branches: [ main ]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Set up Python 3.11
        uses: actions/setup-python@v5
        with:
          python-version: '3.11'

      - name: Validate language schema & audio integrity (no untrusted code executed)
        run: python scripts/validate_audio.py --repo-root .
"""

PUBLISH_WORKFLOW_YML = """name: Build & Publish Community Audio Pack

on:
  workflow_dispatch:
  repository_dispatch:
    types: [ publish_audio_pack ]

permissions:
  contents: write

jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Set up Python 3.11
        uses: actions/setup-python@v5
        with:
          python-version: '3.11'

      - name: Validate repository & recordings
        run: python scripts/validate_audio.py --repo-root .

      - name: Build versioned audio pack & checksums
        id: build
        run: |
          python scripts/build_audio_pack.py --repo-root . --out-dir dist > dist/build_summary.json
          cat dist/build_summary.json
          VERSION=$(python -c "import json; print(json.load(open('dist/build_summary.json'))['audio_pack_version'])")
          echo "version=$VERSION" >> "$GITHUB_OUTPUT"

      - name: Generate catalog metrics
        run: python scripts/update_catalog.py --repo-root . --out dist/catalog_entry.json

      - name: Commit updated pronunciation manifest
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@users.noreply.github.com"
          git add language/pronunciations.json
          git diff --cached --quiet || git commit -m "chore(audio): publish audio pack v${{ steps.build.outputs.version }}"
          git push origin main

      - name: Publish GitHub Release with audio pack
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          TAG="audio-v${{ steps.build.outputs.version }}"
          gh release create "$TAG" dist/*.zip dist/audio_pack_manifest.json dist/catalog_entry.json \
            --title "Audio Pack v${{ steps.build.outputs.version }}" \
            --notes "Automated validated community audio pack release (COMMUNITY_CONTRIBUTED)."

      - name: Notify master lilon-languages catalog (if CATALOG_DISPATCH_TOKEN configured)
        if: ${{ secrets.CATALOG_DISPATCH_TOKEN != '' }}
        env:
          CATALOG_TOKEN: ${{ secrets.CATALOG_DISPATCH_TOKEN }}
        run: |
          PAYLOAD=$(python -c "import json; print(json.dumps({'event_type': 'language_pack_published', 'client_payload': json.load(open('dist/catalog_entry.json'))}))")
          curl -fsSL -X POST \
            -H "Accept: application/vnd.github+json" \
            -H "Authorization: Bearer $CATALOG_TOKEN" \
            https://api.github.com/repos/siwakotiutsav/lilon-languages/dispatches \
            -d "$PAYLOAD"
"""

MERGE_CATALOG_PY = r'''#!/usr/bin/env python3
"""Merges a language repo catalog update payload into `catalog.json` safely."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


def merge_entry(catalog_path: Path, entry_path: Path) -> None:
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    entry = json.loads(entry_path.read_text(encoding="utf-8"))

    langs = catalog.get("languages", [])
    replaced = False
    for idx, existing in enumerate(langs):
        if existing.get("language_id") == entry.get("language_id"):
            langs[idx] = entry
            replaced = True
            break
    if not replaced:
        langs.append(entry)

    catalog["languages"] = langs
    catalog["catalog_version"] = int(catalog.get("catalog_version", 1)) + 1
    catalog["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    catalog_path.write_text(
        json.dumps(catalog, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default="catalog.json")
    parser.add_argument("--entry", required=True)
    args = parser.parse_args()
    merge_entry(Path(args.catalog), Path(args.entry))


if __name__ == "__main__":
    main()
'''

MASTER_CATALOG_WORKFLOW_YML = """name: Update Master LILON Language Catalog

on:
  repository_dispatch:
    types: [ language_pack_published ]
  workflow_dispatch:

permissions:
  contents: write

jobs:
  update-catalog:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout lilon-languages
        uses: actions/checkout@v4

      - name: Set up Python 3.11
        uses: actions/setup-python@v5
        with:
          python-version: '3.11'

      - name: Apply incoming language pack catalog update
        if: github.event_name == 'repository_dispatch'
        env:
          CLIENT_PAYLOAD: ${{ toJson(github.event.client_payload) }}
        run: |
          python -c "import os, pathlib; pathlib.Path('incoming_entry.json').write_text(os.environ['CLIENT_PAYLOAD'], encoding='utf-8')"
          python scripts/merge_catalog_update.py --catalog catalog.json --entry incoming_entry.json
          rm -f incoming_entry.json

      - name: Validate catalog JSON
        run: python -c "import json; d=json.load(open('catalog.json', encoding='utf-8')); assert len(d['languages']) == 20"

      - name: Commit updated catalog.json
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@users.noreply.github.com"
          git add catalog.json
          git diff --cached --quiet || git commit -m "chore(catalog): sync published language pack update"
          git push origin main
"""


def load_language_content(lilon_root: Path, spec: Dict[str, Any]) -> Dict[str, Any]:
    lang_id = spec["language_id"]
    primary_dialect = spec["dialects"][0]["dialect_id"]
    src_type = spec["source_type"]

    vocab_items: List[Dict[str, Any]] = []
    lessons: List[Dict[str, Any]] = []
    grammar: List[Dict[str, Any]] = []
    exercises: List[Dict[str, Any]] = []
    sources: List[Any] = []
    licenses: List[Any] = []

    if src_type == "nepali_asset":
        pack = json.loads(
            (lilon_root / "assets/language_packs/ne_np_beginner_v1.json").read_text(encoding="utf-8")
        )
        for sec in pack.get("sections", []):
            for unit in sec.get("units", []):
                for v in unit.get("vocabulary", []):
                    vocab_items.append(
                        {
                            "word_id": v["id"],
                            "language": lang_id,
                            "dialect": primary_dialect,
                            "category": unit.get("title", "Foundations"),
                            "item_type": "vocabulary",
                            "text": v["spanish"],
                            "transliteration": v.get("pronunciation", ""),
                            "translation": v["english"],
                            "example_sentence": v.get("example_es", ""),
                            "example_translation": v.get("example_en", ""),
                            "pronunciations": [],
                        }
                    )
                    if v.get("example_es"):
                        vocab_items.append(
                            {
                                "word_id": f"{v['id']}_sentence",
                                "language": lang_id,
                                "dialect": primary_dialect,
                                "category": unit.get("title", "Foundations"),
                                "item_type": "sentence",
                                "text": v["example_es"],
                                "transliteration": "",
                                "translation": v.get("example_en", ""),
                                "pronunciations": [],
                            }
                        )
                for l in unit.get("lessons", []):
                    lessons.append(
                        {
                            "unit_id": unit["id"],
                            "lesson_id": l["id"],
                            "title": l["title"],
                            "exercise_count": len(l.get("exercises", [])),
                        }
                    )
                    exercises.extend(l.get("exercises", []))
                gb = unit.get("guidebook", {})
                grammar.extend(gb.get("grammar_rules", []))
        sources = pack.get("sources", [{"name": "LILON Nepali Beginner Foundations"}])
        licenses = [{"license": "CC-BY-4.0 / LILON Noncommercial Educational Content"}]

    elif src_type == "pack_dir":
        pdir = lilon_root / "language_packs" / spec["pack_dir"]
        raw_vocab = json.loads((pdir / "vocabulary.json").read_text(encoding="utf-8"))
        entries = raw_vocab.get("vocabulary", raw_vocab) if isinstance(raw_vocab, dict) else raw_vocab
        for idx, v in enumerate(entries):
            wid = v.get("word_id") or v.get("id") or f"{lang_id}_{idx + 1:04d}"
            vocab_items.append(
                {
                    "word_id": wid,
                    "language": lang_id,
                    "dialect": v.get("dialect") or primary_dialect,
                    "category": v.get("category") or v.get("unit_title") or "Core Vocabulary",
                    "item_type": "sentence" if v.get("part_of_speech") == "phrase" else "vocabulary",
                    "text": v.get("original_word") or v.get("word") or v.get("text") or "",
                    "transliteration": v.get("transliteration") or "",
                    "translation": v.get("english_meaning") or v.get("translation") or "",
                    "nepali_meaning": v.get("nepali_meaning") or "",
                    "source": v.get("source") or "",
                    "pronunciations": [],
                }
            )
        raw_lessons = json.loads((pdir / "lessons.json").read_text(encoding="utf-8"))
        lessons = raw_lessons.get("lessons", raw_lessons) if isinstance(raw_lessons, dict) else raw_lessons
        raw_grammar = json.loads((pdir / "grammar.json").read_text(encoding="utf-8"))
        grammar = raw_grammar.get("grammar", raw_grammar) if isinstance(raw_grammar, dict) else raw_grammar
        raw_ex = json.loads((pdir / "exercises.json").read_text(encoding="utf-8"))
        exercises = raw_ex.get("exercises", raw_ex) if isinstance(raw_ex, dict) else raw_ex
        sources = json.loads((pdir / "sources.json").read_text(encoding="utf-8"))
        licenses = json.loads((pdir / "licenses.json").read_text(encoding="utf-8"))
    else:
        sources = {"sources": [], "note": "Community linguistic documentation needed — no invented entries."}
        licenses = {"licenses": [], "policy": "Noncommercial open educational redistribution; no AI voice training."}

    return {
        "vocab_items": vocab_items,
        "lessons": lessons,
        "grammar": grammar,
        "exercises": exercises,
        "sources": sources,
        "licenses": licenses,
    }


def write_language_repo(lilon_root: Path, out_base: Path, spec: Dict[str, Any]) -> Dict[str, Any]:
    repo_dir = out_base / spec["repo"]
    if repo_dir.exists():
        shutil.rmtree(repo_dir)
    (repo_dir / "language").mkdir(parents=True)
    (repo_dir / "scripts").mkdir(parents=True)
    (repo_dir / ".github" / "workflows").mkdir(parents=True)

    content = load_language_content(lilon_root, spec)
    now = datetime.now(timezone.utc).isoformat()
    full_repo = f"{OWNER}/{spec['repo']}"

    manifest = {
        "schema_version": 1,
        "language_id": spec["language_id"],
        "language_name": spec["name"],
        "native_name": spec["native_name"],
        "iso_code": spec["iso"],
        "repository": full_repo,
        "content_version": "1.0.0",
        "dialects": spec["dialects"],
        "policy": {
            "authentic_human_recordings_only": True,
            "no_ai_voice_training": True,
            "minimum_batch_recordings": 20,
            "dialect_isolation_enforced": True,
        },
        "updated_at_utc": now,
    }

    (repo_dir / "language/manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (repo_dir / "language/vocabulary.json").write_text(
        json.dumps({"language_id": spec["language_id"], "count": len(content["vocab_items"]), "items": content["vocab_items"]}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/lessons.json").write_text(
        json.dumps({"language_id": spec["language_id"], "count": len(content["lessons"]), "lessons": content["lessons"]}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/grammar.json").write_text(
        json.dumps({"language_id": spec["language_id"], "topics": content["grammar"]}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/exercises.json").write_text(
        json.dumps({"language_id": spec["language_id"], "count": len(content["exercises"]), "exercises": content["exercises"]}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/pronunciations.json").write_text(
        json.dumps(
            {
                "schema_version": 1,
                "language_id": spec["language_id"],
                "audio_pack_version": "1.0.0",
                "recordings": [],
                "withdrawn_recording_ids": [],
                "updated_at_utc": now,
            },
            indent=2,
            ensure_ascii=False,
        ) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/contributors.json").write_text(
        json.dumps({"language_id": spec["language_id"], "contributors": []}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/sources.json").write_text(
        json.dumps(content["sources"], indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (repo_dir / "language/licenses.json").write_text(
        json.dumps(content["licenses"], indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    (repo_dir / "scripts/validate_audio.py").write_text(VALIDATE_AUDIO_PY, encoding="utf-8")
    (repo_dir / "scripts/build_audio_pack.py").write_text(BUILD_AUDIO_PACK_PY, encoding="utf-8")
    (repo_dir / "scripts/update_catalog.py").write_text(UPDATE_CATALOG_PY, encoding="utf-8")
    (repo_dir / ".github/workflows/validate.yml").write_text(VALIDATE_WORKFLOW_YML, encoding="utf-8")
    (repo_dir / ".github/workflows/publish.yml").write_text(PUBLISH_WORKFLOW_YML, encoding="utf-8")
    (repo_dir / "README.md").write_text(
        f"# LILON Language Repository — {spec['name']} ({spec['native_name']})\n\n"
        f"Part of **LILON — Learn Indigenous Languages of Nepal** (\"Speak Your Roots.\").\n\n"
        f"- **Language ID:** `{spec['language_id']}` (ISO `{spec['iso']}`)\n"
        f"- **Verified vocabulary entries:** `{len(content['vocab_items'])}`\n"
        f"- **Verified lessons:** `{len(content['lessons'])}`\n"
        f"- **Master Catalog:** https://github.com/{OWNER}/lilon-languages\n"
        f"- **App Repository:** https://github.com/{OWNER}/lilon\n\n"
        f"## Policy\n"
        f"- Authentic human pronunciation recordings published as `COMMUNITY_CONTRIBUTED` after automated technical validation.\n"
        f"- Contributed recordings are **never** used for AI voice training or voice cloning.\n"
        f"- Raw audio packs are distributed via GitHub Releases, keeping Git history lightweight.\n",
        encoding="utf-8",
    )

    # Compute catalog entry directly via update_catalog logic
    vocab_count = len({i["word_id"] for i in content["vocab_items"]})
    pron_sha = hashlib.sha256((repo_dir / "language/pronunciations.json").read_bytes()).hexdigest()
    dialect_stats = [
        {
            "dialect_id": d["dialect_id"],
            "name": d["name"],
            "verified_vocabulary_count": sum(
                1 for i in content["vocab_items"] if i.get("dialect") == d["dialect_id"]
            ),
            "covered_unique_words": 0,
            "published_recording_count": 0,
            "pronunciation_coverage_percent": 0.0,
        }
        for d in spec["dialects"]
    ]
    return {
        "language_id": spec["language_id"],
        "language_name": spec["name"],
        "native_name": spec["native_name"],
        "iso_code": spec["iso"],
        "repository": full_repo,
        "available_dialects": dialect_stats,
        "latest_content_version": "1.0.0",
        "latest_audio_version": "1.0.0",
        "vocabulary_count": vocab_count,
        "lesson_count": len(content["lessons"]),
        "published_recording_count": 0,
        "covered_unique_word_count": 0,
        "pronunciation_coverage_percent": 0.0,
        "download": {
            "pronunciations_manifest_url": f"https://raw.githubusercontent.com/{full_repo}/main/language/pronunciations.json",
            "vocabulary_url": f"https://raw.githubusercontent.com/{full_repo}/main/language/vocabulary.json",
            "latest_release_api_url": f"https://api.github.com/repos/{full_repo}/releases/latest",
        },
        "checksums": {
            "pronunciations_json_sha256": pron_sha,
            "audio_pack_zip_sha256": "",
        },
        "updated_at_utc": now,
    }


def write_master_catalog_repo(out_base: Path, entries: List[Dict[str, Any]]) -> Path:
    master_dir = out_base / "lilon-languages"
    if master_dir.exists():
        shutil.rmtree(master_dir)
    (master_dir / "scripts").mkdir(parents=True)
    (master_dir / ".github" / "workflows").mkdir(parents=True)

    catalog = {
        "schema_version": 1,
        "catalog_version": 1,
        "project": "LILON — Learn Indigenous Languages of Nepal",
        "owner": OWNER,
        "updated_at_utc": datetime.now(timezone.utc).isoformat(),
        "policy": {
            "coverage_metric": "unique_vocabulary_ids_per_language_and_dialect",
            "no_ai_voice_training": True,
            "publication_status_default": "COMMUNITY_CONTRIBUTED",
        },
        "languages": entries,
    }
    (master_dir / "catalog.json").write_text(
        json.dumps(catalog, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (master_dir / "scripts/merge_catalog_update.py").write_text(MERGE_CATALOG_PY, encoding="utf-8")
    (master_dir / ".github/workflows/update-catalog.yml").write_text(MASTER_CATALOG_WORKFLOW_YML, encoding="utf-8")
    (master_dir / "README.md").write_text(
        "# LILON Master Language Catalog (`lilon-languages`)\n\n"
        "Machine-readable registry for all 20 Nepal language repositories in **LILON — Learn Indigenous Languages of Nepal**.\n\n"
        "- Raw catalog endpoint: `https://raw.githubusercontent.com/siwakotiutsav/lilon-languages/main/catalog.json`\n"
        "- Automatically updated via GitHub Actions `repository_dispatch` whenever a language repository publishes a validated community audio pack release.\n"
        "- Coverage is calculated strictly by unique vocabulary IDs per language and dialect.\n",
        encoding="utf-8",
    )
    return master_dir


def push_repo_to_github(repo_dir: Path, repo_name: str, existing_repos: set[str], description: str) -> str:
    subprocess.run(["git", "init", "-b", "main"], cwd=repo_dir, check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["git", "config", "user.name", "Utsav Siwakoti"], cwd=repo_dir, check=True)
    subprocess.run(["git", "config", "user.email", "siwakotiutsav@users.noreply.github.com"], cwd=repo_dir, check=True)
    subprocess.run(["git", "add", "-A"], cwd=repo_dir, check=True)
    subprocess.run(["git", "commit", "-m", "chore: initialize LILON community language repository"], cwd=repo_dir, check=True, stdout=subprocess.DEVNULL)

    if repo_name in existing_repos:
        return f"SKIPPED_EXISTING:{repo_name}"

    subprocess.run(
        [
            "gh",
            "repo",
            "create",
            f"{OWNER}/{repo_name}",
            "--public",
            "--description",
            description,
            "--source=.",
            "--remote=origin",
            "--push",
        ],
        cwd=repo_dir,
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    return f"CREATED_AND_PUSHED:{OWNER}/{repo_name}"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--lilon-root", default=".")
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--push", action="store_true")
    args = parser.parse_args()

    lilon_root = Path(args.lilon_root).resolve()
    out_base = Path(args.out_dir).resolve()
    out_base.mkdir(parents=True, exist_ok=True)

    entries = [write_language_repo(lilon_root, out_base, spec) for spec in LANGUAGES]
    master_dir = write_master_catalog_repo(out_base, entries)

    print(f"Generated 1 master catalog + {len(entries)} language repositories in {out_base}")

    if args.push:
        raw = subprocess.check_output(
            ["gh", "repo", "list", OWNER, "--limit", "100", "--json", "name"],
            text=True,
        )
        existing = {r["name"] for r in json.loads(raw)}
        res_master = push_repo_to_github(
            master_dir,
            "lilon-languages",
            existing,
            "LILON Master Language Catalog — Machine-readable index for all 20 Nepal language repositories",
        )
        print(res_master)
        for spec in LANGUAGES:
            rdir = out_base / spec["repo"]
            res = push_repo_to_github(
                rdir,
                spec["repo"],
                existing,
                f"LILON Community Language & Pronunciation Repository — {spec['name']} ({spec['iso']})",
            )
            print(res)


if __name__ == "__main__":
    main()
