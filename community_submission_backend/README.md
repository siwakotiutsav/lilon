# LILON Trusted Community Pronunciation Submission Backend

Zero Firebase. Zero paid services. Zero GitHub access tokens inside the Flutter mobile app.

## Why This Tiny Server Exists
GitHub does not provide a secure anonymous mobile upload endpoint, and embedding a GitHub Personal Access Token (PAT) inside a Flutter APK would expose repository write permissions to anyone who unpacks the app.

This tiny Python standard-library server runs on any free tier (Cloud Run free tier, Render, Fly.io, or your home server):
1. Validates contributor invite codes (`LILON_INVITE_CODES`) and issues signed pseudonymous contributor session tokens.
2. Coordinates 30-minute expiring word reservations so simultaneous contributors do not record the same missing words by accident.
3. Validates submitted WAV batches (format, duration, silence RMS, clipping, duplicates, consent, and minimum-20 rule with `<20` remaining exception).
4. Holds unpublished recordings privately and triggers the target `lilon-lang-<language>` GitHub Actions `publish.yml` workflow via a narrowly scoped server-side token (`GITHUB_LILON_CONTRIB_TOKEN`).
5. Accepts learner error reports and flags suspicious recordings for safe removal from active playback without permanently deleting on a single report.

## Running Locally or on Free-Tier Cloud Run
```bash
export LILON_INVITE_CODES="PILOT-TAMANG-2026,PILOT-NEWAR-2026"
export LILON_SESSION_SECRET="replace-with-random-64-char-secret"
export GITHUB_LILON_CONTRIB_TOKEN="fine-grained-pat-scoped-to-lilon-lang-repos"
python server.py
```
