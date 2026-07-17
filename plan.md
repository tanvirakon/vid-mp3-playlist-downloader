# YouTube Downloader — Project Plan

## Context
A personal YouTube downloader built around the existing `yt-dlp.exe` and `cookies.txt`
in `E:\app install\ytdlp\`. Goal: a **bash/CLI menu** driven from **Git Bash** that
wraps `yt-dlp.exe` to download videos, audio, video segments, and playlists —
using the provided cookies for age-restricted / members-only content.

## Environment (verified)
- `yt-dlp.exe` — v2026.07.04, standalone, no Python needed to run it.
- `cookies.txt` — Netscape format, already works with `--cookies`.
- `ffmpeg` — available at `/c/ffmpeg/bin/ffmpeg` (needed for muxing + segment cuts).
- Shell: **Git Bash** (`bash`). Python only if a helper script truly needs it
  (a venv would be created first). Initial design is pure bash.

## Defaults
- **Output base:** `E:\` (plain root of E: drive, no subfolders).
  Files are saved directly to `E:\` (e.g. `E:\Video Title [ID].mp4`).
- **Cookies:** always passed via `--cookies "E:/app install/ytdlp/cookies.txt"`.
- **yt-dlp binary:** resolved via `YTDLP="E:/app install/ytdlp/yt-dlp.exe"`.

---

## Phased Build

### Phase 1 — Full Video Download (MVP) ✅ start here
Menu option: **1) Download video**
1. Prompt for YouTube URL.
2. Prompt for quality preset:
   - `best` (default), `1080p`, `720p`, `480p`, `audio-only` (handled later).
3. Pick output subfolder (default `video/`).
4. Run:
   ```bash
   yt-dlp.exe --cookies cookies.txt -f "bestvideo[height<=1080]+bestaudio/best" \
     -o "E:/%(title)s [%(id)s].%(ext)s" "<URL>"
   ```
5. Show progress + success/failure message, log to `downloads/log.txt`.
6. Loop back to main menu.

### Phase 2 — Audio Download
Menu option: **2) Download audio**
- `yt-dlp.exe --cookies cookies.txt -x --audio-format mp3 --audio-quality 0 -o "E:/%(title)s [%(id)s].%(ext)s" ...`
- Save to `E:\`. Preset choice: mp3 / m4a / opus, bitrate.

### Phase 3 — Portion / Segment
Menu option: **3) Download clip (portion)**
- User enters start + end timestamps (e.g. `00:30` to `02:15`).
- Use **download-only-the-part** approach:
  ```bash
  yt-dlp.exe --cookies cookies.txt --download-sections "*00:30-02:15" \
    -f "bestvideo+bestaudio/best" -o "E:/%(title)s [%(id)s].%(ext)s" "<URL>"
  ```
- Notes: `--download-sections` requires ffmpeg (present). Falls back to flag if
  unsupported on a given site. Save to `E:\`.

### Phase 4 — Playlist Support
Menu option: **4) Download playlist**
- Enter playlist URL.
- Options: all / index range (e.g. `1-5`) / single item.
- Parallel/sequential control + per-item naming with playlist index.
- Save to `E:\<playlist_title>\` (one folder per playlist, directly on E:).

### Phase 5 — Extras / Polish
- Resume interrupted downloads (`--continue`).
- Archive file to skip already-downloaded items (`--download-archive`).
- Subtitle / caption download toggle.
- Thumbnail download toggle.
- Configurable defaults via a small `config.sh` (output dir, default quality).
- Basic error handling + colored menu.

---

## File Layout (proposed)
```
E:\app install\ytdlp\
├── yt-dlp.exe
├── cookies.txt
├── ytdlp-menu.sh        # main CLI menu (Git Bash)
├── lib/                 # helper functions (format picking, logging)
│   └── common.sh
├── config.sh            # user-tweakable defaults (output dir, quality)
└── log.txt              # download log (lives in this folder, not on E:\)
```
Output files go directly to `E:\` (or `E:\<playlist_title>\` for playlists).

## Implementation Notes
- Pure bash for the menu; call `yt-dlp.exe` directly (no Python required yet).
- If a future feature needs Python (e.g. advanced metadata), create venv first:
  `python -m venv venv && source venv/bin/activate && pip install ...`
- All paths must handle the space in `E:\app install\ytdlp` (quote variables).
- Run from Git Bash: `bash ytdlp-menu.sh`. Double-click `run.bat` also works.

## Environment Findings (discovered during Phase 1)
- **JS runtime required:** yt-dlp 2026.07.04 needs a JS runtime to decrypt YouTube.
  The system `node` is v20.18.2 which yt-dlp reports as **unsupported**. A portable
  **Node 22** is bundled at `tools/node22/node.exe` and passed via
  `--js-runtimes node:<path>`. Do NOT rely on the system node.
- **Cookies are INVALID:** the provided `cookies.txt` is rotated/expired — using it
  makes YouTube return "Video unavailable" even for public videos. A **cookie toggle
  (option `c`)** was added: default OFF so public downloads work; turn ON only after
  re-exporting fresh cookies from the browser. Re-export with a browser extension
  (e.g. "Get cookies.txt" / "Cookie-Editor") while logged in.
- ffmpeg (at `/c/ffmpeg/bin/ffmpeg`) is present and used automatically for muxing.


## Open Questions / Assumptions
- Output assumed under `E:\app install\ytdlp\downloads\` unless you want a flatter
  `E:/` root. (You said "just on E: drive" — confirm.)
- Playlist parallel download: sequential by default for stability.
- No GUI — bash menu only, per your choice.

## Next Step
On approval, implement **Phase 1** (full video download menu) first, verify on a
real URL, then proceed phase by phase.
