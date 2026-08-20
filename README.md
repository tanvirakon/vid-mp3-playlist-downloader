# ytdlp — Personal YouTube Downloader

A simple **bash/CLI menu** for Git Bash that wraps `yt-dlp.exe` to download
YouTube videos, audio, clips, and playlists. Designed to be runnable with
**zero setup** once the folder is in place.

---

## Requirements

- **Windows** + **Git Bash** (any recent version)
- **ffmpeg** on `PATH` (e.g. `C:\ffmpeg\bin`) — used for muxing, MP3
  extraction, and clip trimming
- A bundled **Node 22** runtime ships in `tools/node22/` and is required
  by `yt-dlp` 2026.07+ (the system `node` v20 is **not** supported)

No Python needed. No installation. Just run the menu.

---

## Quick start

```bash
cd /e/code\ i\ write/ytdlp
bash ytdlp.sh
```

You'll see:

```
==============================================
        YouTube Downloader (yt-dlp)
==============================================
  Output : E:/
==============================================
 1) Download video (best quality, optional clip)
 2) Download audio as MP3 (best quality)
 3) Download playlist
 q) Quit
```

Pick a number, paste a YouTube URL, done.

---

## Features

### 1. Download video (best quality + optional clip)

Downloads a single video at the **best available quality** (DASH,
up to 4K / 1080p60+). Output goes to `E:\` by default.

**Optional inline clip syntax** — append timestamps after the URL:

| Input | Result |
|---|---|
| `https://youtu.be/abc` | Full video |
| `https://youtu.be/abc 0:4` | From 0:04 to the end |
| `https://youtu.be/abc _ 5:30` | From the start to 5:30 |
| `https://youtu.be/abc 0:4 _ 5:30` | From 0:04 to 5:30 |

Timestamps accept `SS`, `MM:SS`, or `HH:MM:SS`.

### 2. Download audio as MP3

Extracts the best-quality audio track and saves it as an **MP3**
(libmp3lame VBR quality `0` = highest). Same `E:\` output.

### 3. Download playlist

Paste a playlist URL, then choose:
- **all** — every item in the playlist
- **range** — e.g. `1-5`, `10-20`
- **single** — e.g. `3` (item index)

Files are saved to `E:\<playlist_title>\` with names like
`01 - Video Title [VIDEOID].mp4`. Downloads run **sequentially** so a
single bad item doesn't kill the rest (`--ignore-errors`).

---

## File layout

```
ytdlp/
├── yt-dlp.exe            # standalone yt-dlp binary  [NOT in repo, see Setup]
├── ytdlp.sh              # the CLI menu (entry point)
├── lib/
│   └── common.sh         # paths, banner, logging helpers
├── tools/
│   └── node22/           # bundled Node 22             [NOT in repo, see Setup]
├── plan.md               # original project plan
├── done.md               # status & handoff notes
└── README.md             # this file
```

> ⚠️ **`lib/` must not be deleted.** The menu sources `lib/common.sh`.
> `tools/node22/` and `yt-dlp.exe` are excluded from the repo because
> they're large and re-downloadable — see **Setup** below.

---

## Setup (after cloning)

1. **yt-dlp**: download `yt-dlp.exe` from
   [yt-dlp releases](https://github.com/yt-dlp/yt-dlp/releases)
   (latest, e.g. `yt-dlp.exe`) and place it in this folder.
2. **Node 22**: download the **Windows 64-bit ZIP** (not the installer)
   from [nodejs.org](https://nodejs.org/dist/v22/) and extract it to
   `tools/node22/` so that `tools/node22/node.exe` exists.
   The system `node` v20 is **not** supported by yt-dlp 2026.07+.

The script auto-detects its install location from the script's path, so
it works from any clone location.

---

## Output

By default everything saves to `E:\` (the root of the `E:` drive).
- Single videos / audio → `E:\Video Title [VIDEOID].mp4`
- Playlists → `E:\<Playlist Title>\NN - Video Title [VIDEOID].mp4`

To change the output directory, edit `OUTPUT_DIR` in `lib/common.sh`.

---

## Defaults (in `lib/common.sh`)

| Variable | Value | Meaning |
|---|---|---|
| `OUTPUT_DIR` | `E:/` | Where files are saved |
| `DEFAULT_VIDEO_FORMAT` | `bv*+ba/b` | Best video + best audio, merged (DASH, 4K/1080p60+) |
| `DEFAULT_AUDIO_FORMAT` | `mp3` | Audio codec for option 2 |
| `DEFAULT_AUDIO_QUALITY` | `0` | libmp3lame VBR: `0`=best, `10`=worst |
| `CLIP_EXACT_SEEK_WARN_SEC` | `600` | Warn before frame-accurate seek on clips longer than this |

---

## Troubleshooting

- **"Video unavailable" on public videos** → The bundled Node runtime
  is missing or broken. Check that `tools/node22/node.exe` exists and
  runs. If YouTube changed again, re-bundle a newer Node.
- **"Cannot parse data" on a Facebook Reel you can watch in browser** →
  Facebook is serving yt-dlp a login page. Export your Facebook cookies
  to `cookies.txt` in this folder (Netscape format) while you are logged
  in, then retry. See `cookies.txt.example` for the expected format.
- **"ffmpeg not found"** → Install ffmpeg and add `C:\ffmpeg\bin` to
  your `PATH`.
- **Clip output is wrong length** → Look for leftover
  `E:\.__clip_src.*` or `E:\.__clip_final.*` temp files; a stuck
  `ffmpeg`/`yt-dlp` process can leave them behind.
- **Git Bash "command not found"** → Run via `bash ytdlp-menu.sh` from
  inside the folder, or double-click `run.bat` if you have one.

---

## Notes

- Keep `yt-dlp.exe` up to date. YouTube changes frequently, and older versions
  can stop working with errors like `HTTP Error 403: Forbidden`. Download the
  latest `yt-dlp.exe` from the [official releases](https://github.com/yt-dlp/yt-dlp/releases)
  and replace the one in this folder.
- The script will automatically use a `cookies.txt` file in this folder
  (Netscape format) if you place one there. This is required for some
  Facebook Reels that are only visible when logged in, and useful for
  age-restricted / members-only content. Export fresh cookies from your
  browser while logged in (see `cookies.txt.example`).
- `yt-dlp`'s `--download-sections` flag ignores the start bound on
  current YouTube, so clips use a two-step method: download `0..END`,
  then trim the head locally with ffmpeg. Frame-accurate seek can be
  slow on long clips — you'll be warned above 10 minutes.
