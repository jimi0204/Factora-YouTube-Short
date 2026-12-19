import json
import os
import sys
from pathlib import Path

from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

SCOPES = ["https://www.googleapis.com/auth/youtube.upload"]
VIDEO_DIR = Path("videos")
META_DIR = Path("metadata")
UPLOADED_DIR = Path("uploaded")

def youtube_client():
    required = ["YOUTUBE_CLIENT_ID", "YOUTUBE_CLIENT_SECRET", "YOUTUBE_REFRESH_TOKEN"]
    missing = [name for name in required if not os.environ.get(name)]
    if missing:
        raise RuntimeError("Missing GitHub Actions secrets: " + ", ".join(missing))

    creds = Credentials(
        token=None,
        refresh_token=os.environ["YOUTUBE_REFRESH_TOKEN"],
        token_uri="https://oauth2.googleapis.com/token",
        client_id=os.environ["YOUTUBE_CLIENT_ID"],
        client_secret=os.environ["YOUTUBE_CLIENT_SECRET"],
        scopes=SCOPES,
    )
    return build("youtube", "v3", credentials=creds)

def main():
    VIDEO_DIR.mkdir(exist_ok=True)
    META_DIR.mkdir(exist_ok=True)
    UPLOADED_DIR.mkdir(exist_ok=True)

    videos = sorted(VIDEO_DIR.glob("*.mp4"))
    if not videos:
        print("No .mp4 files found in videos/. Nothing to upload.")
        return

    video = videos[0]
    metadata_file = META_DIR / f"{video.stem}.json"
    if not metadata_file.exists():
        raise FileNotFoundError(
            f"Missing metadata file: {metadata_file}. "
            "Create a JSON file with title and description before uploading."
        )

    data = json.loads(metadata_file.read_text(encoding="utf-8"))
    title = str(data.get("title", "")).strip()
    description = str(data.get("description", "")).strip()
    if not title:
        raise ValueError(f"{metadata_file} must contain a non-empty 'title'.")

    tags = data.get("tags", [])
    if not isinstance(tags, list):
        raise ValueError("'tags' must be a JSON array of strings.")

    privacy = os.environ.get("YOUTUBE_PRIVACY_STATUS", "private").lower()
    if privacy not in {"private", "unlisted", "public"}:
        raise ValueError("YOUTUBE_PRIVACY_STATUS must be private, unlisted, or public.")

    youtube = youtube_client()
    body = {
        "snippet": {
            "title": title[:100],
            "description": description,
            "tags": [str(tag) for tag in tags][:500],
            "categoryId": str(data.get("categoryId", "22")),
        },
        "status": {
            "privacyStatus": privacy,
            "selfDeclaredMadeForKids": bool(data.get("madeForKids", False)),
        },
    }

    request = youtube.videos().insert(
        part="snippet,status",
        body=body,
        media_body=MediaFileUpload(str(video), chunksize=-1, resumable=True),
    )
    response = request.execute()
    video_id = response.get("id")
    print(f"Upload successful. YouTube video ID: {video_id}")

    # Move processed files so the next run does not upload them again.
    target_video = UPLOADED_DIR / video.name
    video.replace(target_video)
    if metadata_file.exists():
        metadata_file.replace(UPLOADED_DIR / metadata_file.name)

    # Store a small receipt without credentials.
    receipt = {
        "video_id": video_id,
        "title": title[:100],
        "privacyStatus": privacy,
    }
    (UPLOADED_DIR / f"{video.stem}.upload.json").write_text(
        json.dumps(receipt, indent=2), encoding="utf-8"
    )

if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise
