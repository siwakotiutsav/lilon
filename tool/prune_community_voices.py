#!/usr/bin/env python3
"""
LILON v4.0.0 — Smart Voice Capping & Diversity Pruning Tool

Keeps per `(dialect_id, word_id)` ONLY the highest-rated diverse subset so
offline audio packs and repository storage remain lean:
  - Top 3 `male` voices
  - Top 3 `female` voices
  - Top 2 `child` voices (`child_male` + `child_female` combined)
  - Top 1 `other` / mascot-paired voice

Safety invariants:
  - NEVER deletes the last remaining eligible recording for a word.
  - Archives pruned recording metadata into `pruned_archive_log.json`.
  - Removes pruned WAV files from `audio_packs/<lang>/` when present.
  - Recomputes `language_packs/catalog.json` SHA-256 hashes & sizes cleanly.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Tuple

DEFAULT_BUCKET_CAPS: Dict[str, int] = {
    "male": 3,
    "female": 3,
    "child": 2,
    "other": 1,
}


def voice_category_to_bucket(raw_category: str | None) -> str:
    norm = (raw_category or "other").strip().lower()
    if norm == "male":
        return "male"
    if norm == "female":
        return "female"
    if norm in ("child", "child_male", "child_female"):
        return "child"
    return "other"


def is_eligible_active(rec: dict) -> bool:
    status = str(rec.get("publication_status", "")).upper()
    playable = status in (
        "COMMUNITY_CONTRIBUTED",
        "COMMUNITY_CREATED",
        "NATIVE_SPEAKER_VERIFIED",
    )
    return playable and not rec.get("withdrawn", False) and not rec.get("flagged", False)


def _rank_key(rec: dict) -> Tuple[int, int, int, str, str]:
    upvotes = int(rec.get("upvotes", 0))
    downvotes = int(rec.get("downvotes", 0))
    net_score = int(rec.get("net_score", upvotes - downvotes))
    tech_pass = 1 if str(rec.get("validation_status", "")) == "TECHNICAL_PASS" else 0
    submitted = str(rec.get("submitted_at_utc", ""))
    rec_id = str(rec.get("recording_id", ""))
    # Sort descending by net_score, upvotes, tech_pass, recency; ascending by rec_id for determinism
    return (-net_score, -upvotes, -tech_pass, "" if not submitted else submitted, rec_id)


def _sort_recordings_desc(items: List[dict]) -> List[dict]:
    return sorted(
        items,
        key=lambda r: (
            -(int(r.get("net_score", int(r.get("upvotes", 0)) - int(r.get("downvotes", 0))))),
            -int(r.get("upvotes", 0)),
            -(1 if str(r.get("validation_status", "")) == "TECHNICAL_PASS" else 0),
            # Invert recency by sorting twice or negating timestamp if ISO
            str(r.get("recording_id", "")),
        ),
    )


def prune_recordings_list(
    recordings: List[dict],
    bucket_caps: Dict[str, int] | None = None,
) -> Tuple[List[dict], List[dict]]:
    """Pure deterministic pruning function shared by CLI and server.py."""
    caps = dict(DEFAULT_BUCKET_CAPS if bucket_caps is None else bucket_caps)
    groups: Dict[Tuple[str, str], List[dict]] = {}
    inactive: List[dict] = []

    for rec in recordings:
        if not is_eligible_active(rec):
            inactive.append(rec)
            continue
        key = (str(rec.get("dialect_id", "")), str(rec.get("word_id", "")))
        groups.setdefault(key, []).append(rec)

    kept: List[dict] = list(inactive)
    pruned: List[dict] = []

    for _key, group in groups.items():
        by_bucket: Dict[str, List[dict]] = {}
        for rec in group:
            bucket = voice_category_to_bucket(rec.get("voice_category"))
            by_bucket.setdefault(bucket, []).append(rec)

        group_kept: List[dict] = []
        group_pruned: List[dict] = []

        for bucket, items in by_bucket.items():
            # Sort deterministically: highest net_score, highest upvotes, technical pass, newest submitted_at_utc
            ordered = sorted(
                items,
                key=lambda r: str(r.get("submitted_at_utc", "")),
                reverse=True,
            )
            ordered = _sort_recordings_desc(ordered)
            cap = caps.get(bucket, 1)
            for idx, rec in enumerate(ordered):
                if idx < cap:
                    group_kept.append(rec)
                else:
                    group_pruned.append(rec)

        # Safety invariant: NEVER delete the last remaining recording for a word
        if not group_kept and group_pruned:
            ordered_fallback = _sort_recordings_desc(group_pruned)
            group_kept.append(ordered_fallback[0])
            group_pruned = ordered_fallback[1:]

        kept.extend(group_kept)
        pruned.extend(group_pruned)

    return kept, pruned


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def prune_language_directory(repo_root: Path, folder: str, dry_run: bool = False) -> dict:
    lang_dir = repo_root / "language_packs" / folder
    pron_file = lang_dir / "pronunciations.json"
    if not pron_file.exists():
        return {"folder": folder, "kept": 0, "pruned": 0, "files_removed": 0}

    doc = json.loads(pron_file.read_text(encoding="utf-8"))
    recordings = doc.get("recordings", [])
    kept, pruned = prune_recordings_list(recordings)

    files_removed = 0
    if pruned and not dry_run:
        # Archive pruned metadata in pruned_archive_log.json
        archive_file = lang_dir / "pruned_archive_log.json"
        archive_entries = []
        if archive_file.exists():
            try:
                archive_entries = json.loads(archive_file.read_text(encoding="utf-8"))
            except Exception:
                archive_entries = []
        now_iso = datetime.now(timezone.utc).isoformat()
        for item in pruned:
            archive_entries.append({"pruned_at_utc": now_iso, "recording": item})
        archive_file.write_text(json.dumps(archive_entries, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

        # Remove pruned WAV files from audio_packs/<folder>/ when present
        audio_dir = repo_root / "audio_packs" / folder
        if audio_dir.exists():
            for item in pruned:
                rec_id = str(item.get("recording_id", "")).strip()
                if not rec_id:
                    continue
                for candidate in audio_dir.rglob(f"{rec_id}.wav"):
                    candidate.unlink(missing_ok=True)
                    files_removed += 1

        doc["recordings"] = kept
        doc["updated_at_utc"] = now_iso
        pron_file.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    return {
        "folder": folder,
        "kept": len(kept),
        "pruned": len(pruned),
        "files_removed": files_removed,
    }


def refresh_catalog_hashes(repo_root: Path) -> None:
    catalog_file = repo_root / "language_packs" / "catalog.json"
    if not catalog_file.exists():
        return
    catalog = json.loads(catalog_file.read_text(encoding="utf-8"))
    for lang in catalog.get("languages", []):
        folder = str(lang.get("folder") or lang.get("language_id") or "")
        pron_file = repo_root / "language_packs" / folder / "pronunciations.json"
        if not pron_file.exists():
            continue
        raw = pron_file.read_bytes()
        doc = json.loads(raw.decode("utf-8"))
        active = [r for r in doc.get("recordings", []) if is_eligible_active(r)]
        unique_words = {str(r.get("word_id", "")) for r in active if r.get("word_id")}
        lang["published_recording_count"] = len(active)
        lang["covered_unique_word_count"] = len(unique_words)
        checksums = lang.setdefault("checksums", {})
        checksums["pronunciations_json_sha256"] = sha256_bytes(raw)
        checksums["pronunciations_json_bytes"] = len(raw)

    catalog["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    out = json.dumps(catalog, indent=2, ensure_ascii=False) + "\n"
    catalog_file.write_text(out, encoding="utf-8")

    snapshot_file = repo_root / "assets" / "community_catalog_snapshot.json"
    if snapshot_file.exists():
        snapshot_file.write_text(out, encoding="utf-8")


def run_self_test() -> None:
    sample = []
    # 5 male -> keep top 3
    for i in range(5):
        sample.append({
            "recording_id": f"m_{i}",
            "dialect_id": "ne-NP",
            "word_id": "ne_v1",
            "voice_category": "male",
            "upvotes": i * 2,
            "downvotes": 0,
            "publication_status": "COMMUNITY_CONTRIBUTED",
            "validation_status": "TECHNICAL_PASS",
            "submitted_at_utc": f"2026-12-0{i+1}T00:00:00Z",
        })
    # 4 female -> keep top 3
    for i in range(4):
        sample.append({
            "recording_id": f"f_{i}",
            "dialect_id": "ne-NP",
            "word_id": "ne_v1",
            "voice_category": "female",
            "upvotes": i * 3,
            "downvotes": 1,
            "publication_status": "COMMUNITY_CONTRIBUTED",
            "validation_status": "TECHNICAL_PASS",
            "submitted_at_utc": f"2026-12-0{i+1}T00:00:00Z",
        })
    # 3 child (2 child_male + 1 child_female) -> keep top 2 combined
    for idx, cat in enumerate(["child_male", "child_female", "child_male"]):
        sample.append({
            "recording_id": f"c_{idx}",
            "dialect_id": "ne-NP",
            "word_id": "ne_v1",
            "voice_category": cat,
            "upvotes": idx + 1,
            "downvotes": 0,
            "publication_status": "COMMUNITY_CONTRIBUTED",
            "validation_status": "TECHNICAL_PASS",
        })
    # 3 other -> keep top 1
    for i in range(3):
        sample.append({
            "recording_id": f"o_{i}",
            "dialect_id": "ne-NP",
            "word_id": "ne_v1",
            "voice_category": "other",
            "upvotes": i,
            "downvotes": 0,
            "publication_status": "COMMUNITY_CONTRIBUTED",
            "validation_status": "TECHNICAL_PASS",
        })
    # Last remaining recording safety check (even with cap=0)
    lone = [{
        "recording_id": "only_one",
        "dialect_id": "ne-NP",
        "word_id": "ne_v2",
        "voice_category": "other",
        "upvotes": 0,
        "downvotes": 5,
        "publication_status": "COMMUNITY_CONTRIBUTED",
    }]

    kept, pruned = prune_recordings_list(sample)
    kept_ids = {r["recording_id"] for r in kept}
    assert len(kept) == 9, f"Expected 9 kept (3M+3F+2C+1O), got {len(kept)}"
    assert len(pruned) == 6, f"Expected 6 pruned, got {len(pruned)}"
    assert {"m_4", "m_3", "m_2"}.issubset(kept_ids)
    assert {"f_3", "f_2", "f_1"}.issubset(kept_ids)
    assert {"c_2", "c_1"}.issubset(kept_ids)
    assert "o_2" in kept_ids

    kept_lone, pruned_lone = prune_recordings_list(lone, bucket_caps={"other": 0})
    assert len(kept_lone) == 1 and kept_lone[0]["recording_id"] == "only_one"
    assert len(pruned_lone) == 0
    print("prune_community_voices.py self-test PASSED (3M / 3F / 2C / 1O + never-delete-last)")


def main() -> None:
    parser = argparse.ArgumentParser(description="Prune community voices with diversity caps.")
    parser.add_argument("--repo-root", default=".", help="Path to LILON repository root")
    parser.add_argument("--language", default="", help="Specific language_packs/<folder> to prune")
    parser.add_argument("--dry-run", action="store_true", help="Report counts without modifying files")
    parser.add_argument("--self-test", action="store_true", help="Run built-in pruning unit assertions")
    args = parser.parse_args()

    if args.self_test:
        run_self_test()
        return

    root = Path(args.repo_root).resolve()
    packs_dir = root / "language_packs"
    folders = [args.language] if args.language else [d.name for d in sorted(packs_dir.iterdir()) if d.is_dir()]
    results = [prune_language_directory(root, f, dry_run=args.dry_run) for f in folders]
    if not args.dry_run:
        refresh_catalog_hashes(root)
    print(json.dumps({"dry_run": args.dry_run, "results": results}, indent=2))


if __name__ == "__main__":
    main()
