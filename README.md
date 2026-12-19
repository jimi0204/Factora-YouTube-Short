# FACTORA YouTube Automation — GitHub Actions starter

This starter uploads **one queued MP4 per run** to the YouTube channel authorized by your OAuth refresh token.

## Important limitations

- This uploads finished videos; it does **not** generate scripts, voiceovers, images, or video edits.
- YouTube decides whether a video is classified as a Short. Use an appropriate vertical format and YouTube's current Shorts requirements.
- GitHub repositories are not ideal video storage. Keep MP4s below GitHub's 100 MB per-file limit; for larger videos, change the workflow to download from secure object storage.
- The workflow defaults to **Private** visibility. Use `workflow_dispatch` and choose Unlisted/Public only after checking the video.
- OAuth apps left in Google's **External / Testing** status generally issue refresh tokens that expire after 7 days when using YouTube upload scopes. Resolve the Google OAuth publishing/verification status before relying on unattended long-running automation.

## 1. Add repository secrets

In GitHub: repository → Settings → Secrets and variables → Actions → New repository secret.

Create these exact secrets using the same Web OAuth client used to authorize OAuth Playground:

- `YOUTUBE_CLIENT_ID`
- `YOUTUBE_CLIENT_SECRET`
- `YOUTUBE_REFRESH_TOKEN`

Never commit credentials or token files to the repository.

## 2. Queue a video

Add an MP4 file under `videos/`, for example:

`videos/first-short.mp4`

Add a matching JSON file under `metadata/`:

`metadata/first-short.json`

Example:

```json
{
  "title": "A surprising historical fact",
  "description": "A short documentary-style fact from FACTORA. #Shorts",
  "tags": ["FACTORA", "history", "facts", "Shorts"],
  "categoryId": "27",
  "madeForKids": false
}
```

The MP4 filename and JSON filename (without extension) must match exactly.

## 3. Run it

Open the repository's **Actions** tab → **FACTORA YouTube Upload** → **Run workflow**.

Choose `private` for the first test. Check the YouTube Studio upload before using public visibility.

The schedule runs daily at 09:00 UTC (10:00 Nigeria time), and processes the first MP4 in alphabetical order. GitHub scheduled workflows can be delayed and are not guaranteed to start at the exact minute.

## 4. After a successful upload

The workflow moves the video and metadata into `uploaded/` and commits an upload receipt containing the YouTube video ID. If upload fails, the video remains in `videos/` for troubleshooting.

## Troubleshooting

- `invalid_grant`: refresh token may be expired/revoked; re-authorize and update the GitHub secret.
- `insufficientPermissions`: authorize with `https://www.googleapis.com/auth/youtube.upload`.
- `quotaExceeded`: check YouTube Data API quota in Google Cloud.
- Missing metadata: add the matching JSON file.
