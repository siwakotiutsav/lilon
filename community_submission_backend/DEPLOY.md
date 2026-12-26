# Deploying the LILON Community Submission Backend (Zero-Cost Render Free Plan)

Zero Firebase. Zero paid services. Zero `pip` dependencies (Python 3 standard library only).

## 4-Step Render Blueprint Deployment

1. **Create a Render Blueprint:**
   - Sign in to [Render](https://render.com) and click **New + → Blueprint**.
   - Connect your GitHub repository **`siwakotiutsav/lilon`**. Render automatically reads the root `render.yaml` (`plan: free`, `rootDir: community_submission_backend`, `startCommand: python3 server.py`, `healthCheckPath: /api/v1/health`).

2. **Add the 3 Required Secrets** (marked `sync: false` in `render.yaml`):
   - `GITHUB_LILON_CONTRIB_TOKEN`: A GitHub **Fine-Grained PAT** scoped **only** to `siwakotiutsav/lilon` with **Contents: Read and Write**.
   - `LILON_SESSION_SECRET`: Any long random string (e.g., 32+ random hex characters) used to sign contributor session tokens.
   - `LILON_ADMIN_SECRET`: Any strong random secret used only for admin moderation endpoints (`/api/v1/admin/withdraw-contributor`).

3. **Deploy & Verify Health Check:**
   - Click **Apply** and wait ~30 seconds for Render to start `python3 server.py`.
   - Open `https://<your-service>.onrender.com/api/v1/health` in your browser and confirm it returns:
     ```json
     {
       "status": "ok",
       "architecture": "single_repository",
       "repository": "siwakotiutsav/lilon",
       "min_batch_size": 20,
       "github_push_configured": true
     }
     ```

4. **Connect in the LILON App:**
   - Open LILON → **Train Voice → Backend Settings** (optional) and enter `https://<your-service>.onrender.com`.
   - Contributor emails stay strictly in private backend storage (`private_submissions/`, gitignored) and are never committed to GitHub.

---

## Optional Docker Fallback (Hugging Face Spaces / Oracle Cloud Always Free)

```bash
cd community_submission_backend
docker build -t lilon-backend .
docker run -p 8090:8090 \
  -e LILON_GITHUB_REPO=siwakotiutsav/lilon \
  -e GITHUB_LILON_CONTRIB_TOKEN=github_pat_... \
  -e LILON_SESSION_SECRET=replace-with-random-secret \
  -e LILON_ADMIN_SECRET=replace-with-admin-secret \
  lilon-backend
```
