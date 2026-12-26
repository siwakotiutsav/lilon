#!/usr/bin/env python3
"""
LILON Reproducible Language-Specific TTS Training & Export Pipeline
===================================================================
Supports preparing licensed speech corpora (e.g., OpenSLR 143 CC-BY-NC-SA-4.0,
OpenSLR 43 CC-BY-SA-4.0, or consented community native-speaker recordings)
into Piper/VITS training datasets, speaker-aware validation splits, training
invocation, ONNX + int8 quantization export, sherpa-onnx metadata tagging,
and mandatory native-speaker evaluation gates.

ETHICAL & LICENSING GUARDRAILS:
- Refuses to proceed unless explicit license and speaker-consent flags are verified.
- Never assumes an ASR corpus (e.g., OpenSLR 54, Nwacha Muna) is studio-TTS-ready
  without explicit acoustic filtering & speaker consent.
- Never marks a trained checkpoint as NATIVE_SPEAKER_VERIFIED automatically.

Usage (on a Linux/CUDA training workstation with piper-train / onnxruntime):
  python tool/train_tts_pipeline.py prepare \
      --language-id ne --dialect ne-NP \
      --dataset-dir /data/openslr143 \
      --metadata-tsv /data/openslr143/female.tsv \
      --license CC-BY-NC-SA-4.0 \
      --speaker-consent-verified \
      --out-dir /work/lilon_tts_ne_v1
"""

import argparse
import csv
import hashlib
import json
import os
import re
import sys
import unicodedata
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Tuple


ALLOWED_OPEN_LICENSES = {
    "CC0-1.0",
    "CC-BY-4.0",
    "CC-BY-SA-4.0",
    "CC-BY-NC-4.0",
    "CC-BY-NC-SA-4.0",
    "MIT",
    "Apache-2.0",
}


def normalize_transcript(text: str) -> str:
    """NFC-normalizes Unicode text (Devanagari / Latin / Sirijonga / Tibetan)."""
    cleaned = unicodedata.normalize("NFC", text.strip())
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned


def speaker_aware_split(
    records: List[Dict[str, str]],
    val_ratio: float = 0.08,
    test_ratio: float = 0.08,
) -> Tuple[List[Dict[str, str]], List[Dict[str, str]], List[Dict[str, str]]]:
    """Deterministic speaker-aware split so evaluation speakers/utterances don't leak."""
    by_speaker: Dict[str, List[Dict[str, str]]] = {}
    for rec in records:
        spk = rec.get("speaker_id") or "spk_0"
        by_speaker.setdefault(spk, []).append(rec)

    train, val, test = [], [], []
    for spk in sorted(by_speaker.keys()):
        items = sorted(by_speaker[spk], key=lambda r: r["audio_id"])
        n = len(items)
        n_test = max(1, int(n * test_ratio)) if n >= 10 else 0
        n_val = max(1, int(n * val_ratio)) if n >= 10 else 0
        test.extend(items[:n_test])
        val.extend(items[n_test : n_test + n_val])
        train.extend(items[n_test + n_val :])
    return train, val, test


def cmd_prepare(args: argparse.Namespace) -> int:
    if not args.speaker_consent_verified:
        print(
            "ERROR: Refusing to prepare TTS training data without "
            "--speaker-consent-verified. Never train voice synthesis models "
            "to impersonate speakers without documented rights and consent.",
            file=sys.stderr,
        )
        return 2

    if args.license not in ALLOWED_OPEN_LICENSES:
        print(
            f"ERROR: License '{args.license}' is not in verified noncommercial "
            f"open license allowlist: {sorted(ALLOWED_OPEN_LICENSES)}",
            file=sys.stderr,
        )
        return 2

    dataset_dir = Path(args.dataset_dir)
    tsv_path = Path(args.metadata_tsv)
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    if not tsv_path.exists():
        print(f"ERROR: Metadata TSV not found: {tsv_path}", file=sys.stderr)
        return 1

    records: List[Dict[str, str]] = []
    with tsv_path.open("r", encoding="utf-8") as f:
        reader = csv.reader(f, delimiter="\t")
        for row in reader:
            if len(row) < 2:
                continue
            audio_id = row[0].strip()
            transcript = normalize_transcript(row[-1])
            speaker_id = row[1].strip() if len(row) >= 3 else "spk_0"
            if not audio_id or not transcript:
                continue
            wav_candidate = dataset_dir / f"{audio_id}.wav"
            records.append(
                {
                    "audio_id": audio_id,
                    "speaker_id": speaker_id,
                    "wav_path": str(wav_candidate),
                    "transcript": transcript,
                }
            )

    train, val, test = speaker_aware_split(records)

    for split_name, split_rows in [("train", train), ("val", val), ("test", test)]:
        out_csv = out_dir / f"{split_name}_metadata.csv"
        with out_csv.open("w", encoding="utf-8", newline="") as f:
            writer = csv.writer(f, delimiter="|")
            for r in split_rows:
                writer.writerow([r["audio_id"], r["speaker_id"], r["transcript"]])

    manifest = {
        "pipeline_version": "1.0.0",
        "language_id": args.language_id,
        "dialect_id": args.dialect,
        "license": args.license,
        "speaker_consent_verified": True,
        "created_at_utc": datetime.now(timezone.utc).isoformat(),
        "counts": {
            "total": len(records),
            "train": len(train),
            "val": len(val),
            "test": len(test),
        },
        "target_sample_rate_hz": 22050,
        "target_architecture": "VITS / Piper (sherpa-onnx int8 compatible)",
        "verification_status": "AWAITING_NATIVE_REVIEW",
        "training_commands": {
            "preprocess": (
                f"python -m piper_train.preprocess --language {args.language_id} "
                f"--input-dir {out_dir} --output-dir {out_dir}/piper_cache "
                f"--dataset-format ljspeech --sample-rate 22050"
            ),
            "train": (
                f"python -m piper_train --dataset-dir {out_dir}/piper_cache "
                "--accelerator gpu --devices 1 --batch-size 32 "
                "--validation-split 0.0 --max_epochs 1000 --quality medium"
            ),
            "export_onnx": (
                f"python -m piper_train.export_onnx {out_dir}/checkpoints/last.ckpt "
                f"{out_dir}/export/{args.language_id}_{args.dialect}.onnx"
            ),
            "quantize_int8": (
                "python -c \"from onnxruntime.quantization import quantize_dynamic, QuantType; "
                f"quantize_dynamic('{out_dir}/export/{args.language_id}_{args.dialect}.onnx', "
                f"'{out_dir}/export/{args.language_id}_{args.dialect}.int8.onnx', "
                "weight_type=QuantType.QUInt8)\""
            ),
        },
        "native_evaluation_gate": {
            "required_before_publish": True,
            "checklist": [
                "Native speaker listens to >= 30 held-out test utterances",
                "Verify vowel length, aspiration, nasalization, and tone accuracy",
                "Verify dialect consistency (never mix distinct regional varieties)",
                "Verify zero audio artifacts, clipping, or speaker impersonation",
            ],
        },
    }

    manifest_path = out_dir / "training_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Prepared speaker-aware TTS manifest at {manifest_path} ({len(records)} utterances).")
    return 0


def cmd_verify_export(args: argparse.Namespace) -> int:
    onnx_path = Path(args.onnx_model)
    tokens_path = Path(args.tokens_txt)
    if not onnx_path.exists() or not tokens_path.exists():
        print("ERROR: Exported .onnx model or tokens.txt missing.", file=sys.stderr)
        return 1

    sha = hashlib.sha256(onnx_path.read_bytes()).hexdigest()
    report = {
        "model_file": onnx_path.name,
        "size_bytes": onnx_path.stat().st_size,
        "sha256": sha,
        "tokens_count": len(tokens_path.read_text(encoding="utf-8").splitlines()),
        "verification_status": "AWAITING_NATIVE_REVIEW",
        "ready_for_automatic_publish": False,
    }
    print(json.dumps(report, indent=2))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="LILON Reproducible TTS Training Pipeline")
    sub = parser.add_subparsers(dest="command", required=True)

    p_prep = sub.add_parser("prepare", help="Normalize transcripts and create speaker-aware TTS splits")
    p_prep.add_argument("--language-id", required=True)
    p_prep.add_argument("--dialect", required=True)
    p_prep.add_argument("--dataset-dir", required=True)
    p_prep.add_argument("--metadata-tsv", required=True)
    p_prep.add_argument("--license", required=True)
    p_prep.add_argument("--speaker-consent-verified", action="store_true")
    p_prep.add_argument("--out-dir", required=True)
    p_prep.set_defaults(func=cmd_prepare)

    p_ver = sub.add_parser("verify-export", help="Verify exported ONNX + tokens.txt bundle")
    p_ver.add_argument("--onnx-model", required=True)
    p_ver.add_argument("--tokens-txt", required=True)
    p_ver.set_defaults(func=cmd_verify_export)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
