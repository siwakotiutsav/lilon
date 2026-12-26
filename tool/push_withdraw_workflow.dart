import 'dart:io';
import 'package:path/path.dart' as p;

const _withdrawPy = r'''#!/usr/bin/env python3
"""
Withdraw or Restore All Recordings by a Specific Contributor (Name or ID).

Usage:
  python scripts/withdraw_contributor.py --contributor "Speaker Name" --action withdraw
  python scripts/withdraw_contributor.py --contributor "contrib_a1b2c3d4" --action restore
"""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


def bump_patch(version: str) -> str:
    parts = [int(x) for x in version.split(".")]
    while len(parts) < 3:
        parts.append(0)
    parts[2] += 1
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--contributor", required=True, help="Contributor pseudonym or contributor_id")
    parser.add_argument("--action", choices=["withdraw", "restore"], default="withdraw")
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    pron_path = repo_root / "language" / "pronunciations.json"
    pron = json.loads(pron_path.read_text(encoding="utf-8"))

    query = args.contributor.strip().lower()
    restore = args.action == "restore"
    withdrawn_ids = set(pron.get("withdrawn_recording_ids", []))
    affected = 0

    for rec in pron.get("recordings", []):
        cid = str(rec.get("contributor_id", "")).strip().lower()
        name = str(rec.get("contributor_pseudonym", "")).strip().lower()
        if query and (cid == query or name == query):
            rec["withdrawn"] = not restore
            rec["publication_status"] = "COMMUNITY_CONTRIBUTED" if restore else "WITHDRAWN"
            rid = rec.get("recording_id", "")
            if restore:
                withdrawn_ids.discard(rid)
            elif rid:
                withdrawn_ids.add(rid)
            affected += 1

    pron["withdrawn_recording_ids"] = sorted(withdrawn_ids)
    pron["audio_pack_version"] = bump_patch(pron.get("audio_pack_version", "1.0.0"))
    pron["updated_at_utc"] = datetime.now(timezone.utc).isoformat()
    pron_path.write_text(json.dumps(pron, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        json.dumps(
            {
                "action": args.action,
                "contributor_query": args.contributor,
                "affected_recordings": affected,
                "new_audio_pack_version": pron["audio_pack_version"],
            },
            indent=2,
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()
''';

const _withdrawWorkflowYml = r'''name: Withdraw or Restore Contributor Voice

on:
  workflow_dispatch:
    inputs:
      contributor:
        description: 'Contributor display name (pseudonym) OR contributor_id'
        required: true
        type: string
      action:
        description: 'Action to perform on all recordings by this contributor'
        required: true
        default: 'withdraw'
        type: choice
        options:
          - withdraw
          - restore

permissions:
  contents: write

jobs:
  moderate-contributor:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout language repository
        uses: actions/checkout@v4

      - name: Set up Python 3.11
        uses: actions/setup-python@v5
        with:
          python-version: '3.11'

      - name: Update contributor recording status
        run: |
          python scripts/withdraw_contributor.py \
            --repo-root . \
            --contributor "${{ inputs.contributor }}" \
            --action "${{ inputs.action }}"

      - name: Recompute catalog metrics
        run: python scripts/update_catalog.py --repo-root . --out catalog_entry.json

      - name: Commit moderation update
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@users.noreply.github.com"
          git add language/pronunciations.json
          git diff --cached --quiet || git commit -m "chore(moderation): ${{ inputs.action }} recordings by ${{ inputs.contributor }}"
          git push origin main

      - name: Notify master lilon-languages catalog (if CATALOG_DISPATCH_TOKEN configured)
        if: ${{ secrets.CATALOG_DISPATCH_TOKEN != '' }}
        env:
          CATALOG_TOKEN: ${{ secrets.CATALOG_DISPATCH_TOKEN }}
        run: |
          PAYLOAD=$(python -c "import json; print(json.dumps({'event_type': 'language_pack_published', 'client_payload': json.load(open('catalog_entry.json'))}))")
          curl -fsSL -X POST \
            -H "Accept: application/vnd.github+json" \
            -H "Authorization: Bearer $CATALOG_TOKEN" \
            https://api.github.com/repos/siwakotiutsav/lilon-languages/dispatches \
            -d "$PAYLOAD"
''';

void _run(List<String> cmd, String cwd) {
  final res = Process.runSync(cmd.first, cmd.sublist(1), workingDirectory: cwd);
  if (res.exitCode != 0) {
    throw ProcessException(cmd.first, cmd.sublist(1), '${res.stdout}\n${res.stderr}', res.exitCode);
  }
}

void main(List<String> args) {
  final baseDir = Directory(
    args.isNotEmpty
        ? args.first
        : r'C:\Users\utsav\.gemini\antigravity\brain\1457c81b-ca0c-4398-bdb7-871bfb5e04e6\scratch\lilon_multi_repos',
  );
  final dirs = baseDir
      .listSync()
      .whereType<Directory>()
      .where((d) => p.basename(d.path).startsWith('lilon-lang-'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final d in dirs) {
    final name = p.basename(d.path);
    File(p.join(d.path, 'scripts', 'withdraw_contributor.py'))
        .writeAsStringSync(_withdrawPy);
    File(p.join(d.path, '.github', 'workflows', 'withdraw-contributor.yml'))
        .writeAsStringSync(_withdrawWorkflowYml);
    _run(['git', 'add', 'scripts/withdraw_contributor.py', '.github/workflows/withdraw-contributor.yml'], d.path);
    final diff = Process.runSync('git', ['diff', '--cached', '--quiet'], workingDirectory: d.path);
    if (diff.exitCode != 0) {
      _run(['git', 'commit', '-m', 'feat(moderation): add withdraw/restore contributor voice script and workflow'], d.path);
      _run(['git', 'push', 'origin', 'main'], d.path);
      stdout.writeln('PUSHED_WITHDRAW_WORKFLOW:$name');
    } else {
      stdout.writeln('UNCHANGED:$name');
    }
  }
}
