import asyncio
import json
import os
import subprocess
import tempfile
import edge_tts
import gspread
from google.oauth2 import service_account
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload


def get_sheets_client():
    raw_sa = os.environ["GOOGLE_SERVICE_ACCOUNT_JSON"]
    sa_info = json.loads(raw_sa)
    scopes = ["https://www.googleapis.com/auth/spreadsheets"]
    creds = service_account.Credentials.from_service_account_info(sa_info, scopes=scopes)
    return gspread.authorize(creds)


def get_youtube_client():
    creds = Credentials(
        token=None,
        refresh_token=os.environ["YT_REFRESH_TOKEN"],
        token_uri="https://oauth2.googleapis.com/token",
        client_id=os.environ["YT_CLIENT_ID"],
        client_secret=os.environ["YT_CLIENT_SECRET"],
        scopes=["https://www.googleapis.com/auth/youtube.upload"],
    )
    return build("youtube", "v3", credentials=creds)


async def generate_voiceover(text: str, output_mp3: str, voice: str = "en-US-GuyNeural"):
    communicate = edge_tts.Communicate(text, voice)
    await communicate.save(output_mp3)


def build_video(audio_path: str, output_mp4: str):
    # Creates a clean 1080x1920 dark background video matched to the audio length
    cmd = [
        "ffmpeg",
        "-y",
        "-f", "lavfi",
        "-i", "color=c=#111827:s=1080x1920:r=30",
        "-i", audio_path,
        "-c:v", "libx264",
        "-tune", "stillimage",
        "-c:a", "aac",
        "-b:a", "192k",
        "-pix_fmt", "yuv420p",
        "-shortest",
        output_mp4,
    ]
    subprocess.run(cmd, check=True)


def upload_to_youtube(youtube, video_path: str, title: str, description: str, privacy: str = "private"):
    body = {
        "snippet": {
            "title": title[:100],
            "description": description[:5000],
            "categoryId": "27",  # Education
        },
        "status": {
            "privacyStatus": privacy,
            "selfDeclaredMadeForKids": False,
        },
    }
    media = MediaFileUpload(video_path, chunksize=-1, resumable=True, mimetype="video/mp4")
    request = youtube.videos().insert(part="snippet,status", body=body, media_body=media)
    response = None
    while response is None:
        _, response = request.next_chunk()
    return response["id"]


def main():
    sheet_id = os.environ["GOOGLE_SHEET_ID"]
    privacy = os.environ.get("YT_PRIVACY_STATUS", "private")

    gc = get_sheets_client()
    ws = gc.open_by_key(sheet_id).worksheet("Sheet1")
    rows = ws.get_all_records()

    youtube = None

    for idx, row in enumerate(rows, start=2):  # Row 1 is headers
        status = str(row.get("Status", "")).strip().upper()
        if status != "APPROVED":
            continue

        title = str(row.get("Title", "")).strip() or str(row.get("Topic", "")).strip() or "Untitled Short"
        script = str(row.get("Script", "")).strip()
        description_base = str(row.get("Description", "")).strip()
        hashtags = str(row.get("Hashtags", "")).strip().replace(",", " ")
        full_description = f"{description_base}\n\n{hashtags}".strip()

        if not script:
            print(f"Skipping row {idx}: empty Script")
            continue

        if youtube is None:
            youtube = get_youtube_client()

        with tempfile.TemporaryDirectory() as tmpdir:
            audio_path = os.path.join(tmpdir, "voice.mp3")
            video_path = os.path.join(tmpdir, "short.mp4")

            asyncio.run(generate_voiceover(script, audio_path))
            build_video(audio_path, video_path)
            video_id = upload_to_youtube(youtube, video_path, title, full_description, privacy=privacy)

        # Find Status column index dynamically
        headers = ws.row_values(1)
        status_col = headers.index("Status") + 1
        ws.update_cell(idx, status_col, "PUBLISHED")
        print(f"Uploaded row {idx} ('{title}') -> YouTube ID: {video_id}")
        break  # Upload one approved row per run to protect quota


if __name__ == "__main__":
    main()
