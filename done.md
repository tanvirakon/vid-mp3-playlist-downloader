# done.md — YouTube Downloader Status

> Handoff doc. Context was getting long; this captures what works, how to use it,
> and what's left. Last verified: Phase 1–4 functional (all planned phases done).

## Files
```
E:\app install\ytdlp\
├── yt-dlp.exe            # standalone, v2026.07.04
├── ytdlp-menu.sh        # Git Bash CLI menu (all logic)
├── run.bat              # double-click launcher (opens menu in Git Bash)
├── lib/common.sh        # paths, banner, logging helpers
├── tools/node22/        # bundled Node 22 (REQUIRED by yt-dlp, see notes)
├── log.txt              # download log
└── plan.md             # original phased plan
```
Launcher: double-click `run.bat` (or `bash ytdlp-menu.sh` from Git Bash).
Git Bash is at `E:\app install\Git\git-bash.exe`.

## What works (verified)
- **Option 1 — Video (best quality) + optional clip.** All-in-one.
  - Plain link → full video, saved to `E:\`.
  - `URL 0:4`        → from 0:04 to end.
  - `URL _ 5:30`     → from start to 5:30.
  - `URL 0:4 _ 5:30` → from 0:04 to 5:30.
  - Live progress shown during download and trim. Final length printed.
- **Option 2 — Audio as MP3** (best quality, `--audio-quality 0`).
  Prints `Total length : HH:MM:SS` and saved path.
- **Option 3 — Playlist download** (`ytdlp-menu.sh:304`).
  - Fetches playlist title + item count via `--flat-playlist`.
  - Choice: **all** / **range** (e.g. `1-5`) / **single item** (e.g. `3`).
  - Saved to `E:\<playlist_title>\` with `NN - Title [ID].ext` naming.
  - Sequential (`--yes-playlist`, no concurrency) with `--continue` and
    `--ignore-errors` so one bad item doesn't kill the rest.
  - Honors optional `PLAYLIST_ARCHIVE` (download-archive) from config if set.

## How clipping actually works (important)
yt-dlp's `--download-sections` **ignores the START bound** on current YouTube
(verified: it logs the range but downloads from 0:00 anyway), and **ffmpeg
cannot fetch YouTube's signed URLs directly (HTTP 403)**. So the reliable
method used is a hybrid:
1. yt-dlp downloads **0..END** via `--download-sections` (saves the tail;
   for a 1h video + `0:10 _ 0:20` it only pulls the first 20s, NOT the
   whole video).
2. ffmpeg trims the head locally (instant, re-encodes to mp4, CRF 18).
For a **start-only** clip (no end, e.g. `URL 5:00`) it must download from
0:00 — unavoidable on current YouTube without the whole file.
A pure "download only the bytes I want, never the head" is currently NOT
possible via yt-dlp/ffmpeg + YouTube (both limitations above).

## Key technical findings (hard-won, keep in mind)
- **Node runtime required:** yt-dlp 2026.07.04 needs a JS runtime; the
  system `node` is v20 (unsupported). **Node 22 is bundled** at
  `tools/node22/node.exe` and passed via `--js-runtimes`. Do NOT remove it.
- **Cookies removed:** the provided `cookies.txt` was invalid/rotated and
  *broke* all extraction (even public videos → "Video unavailable"). Deleted.
  If age-restricted/members content is ever needed, re-export fresh cookies
  and re-add a toggle.
- **ffmpeg must be on PATH** (it is: `C:\ffmpeg\bin`). Used for muxing,
  mp3 extraction, and clip trimming.
- **Filename gotcha:** YouTube titles with full-width/special chars broke
  ffmpeg path matching. Fixed by downloading the clip source to a controlled
  temp path `E:\.__clip_src.%(ext)s` and using `yt-dlp --print filename`
  for the neat final name. Cleanup of `.__clip_*` / `.__clip_final*` happens
  in-script.

## What's left to build
All planned phases (1–4) are done. Remaining items are optional polish
(none required by the original plan):
   - DASH best-quality (1080p60/4K) for clips — currently clips use a single
     progressive stream (up to 1080p30) via `-c copy`-style re-encode.
   - Subtitles / thumbnail download toggles.
   - `config.sh` for user-tweakable defaults (output dir, default quality) —
     referenced in `common.sh:12` but file not yet created; defaults are
     hard-coded in `ytdlp-menu.sh` for now (`DEFAULT_VIDEO_FORMAT`,
     `DEFAULT_AUDIO_FORMAT`, `DEFAULT_AUDIO_QUALITY`, `OUTPUT_DIR`).
   - Parallel playlist download (currently sequential by design).
   - Exact frame-accurate clip start (current seek lands on nearest keyframe
     unless clip is short — see warning in `download_video`).
   - Note: `--continue` and `--download-archive` (via `PLAYLIST_ARCHIVE`)
     are already wired into the playlist path; resume is automatic.

## Quick test checklist if something breaks later
- `yt-dlp.exe --version` and `tools/node22/node.exe --version` both run.
- If "Video unavailable" on public videos → likely Node runtime missing/broken,
  or YouTube changed again (re-bundle a newer Node).
- If clips fail with 403 → YouTube throttling the specific video's URL after
  repeated hits; wait a few minutes and retry (not a script bug).
- If a clip output is wrong length → check the `.__clip_*` temp files are
  being cleaned up; a stuck ffmpeg/yt-dlp process can leave `.part` files.
