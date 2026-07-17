#!/usr/bin/env bash
# common.sh — shared config & helpers for the YouTube downloader
# Sourced by ytdlp-menu.sh

# --- Paths (auto-detected from this file's location) ---
# Resolves to the folder ytdlp-menu.sh lives in, regardless of where the
# user cloned the repo. Falls back to the historical install path.
if [ -z "$SCRIPT_DIR" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
YTDLP="$SCRIPT_DIR/yt-dlp.exe"
NODE_RUNTIME="$SCRIPT_DIR/tools/node22/node.exe"
LOG_FILE="$SCRIPT_DIR/log.txt"

# --- Defaults (edit here if you need to change anything) ---
OUTPUT_DIR="E:/"
DEFAULT_VIDEO_FORMAT="bv*+ba/b"          # best video + best audio, merged (DASH, 4K/1080p60+)
DEFAULT_AUDIO_FORMAT="mp3"                # mp3 / m4a / opus / wav / flac
DEFAULT_AUDIO_QUALITY="0"                 # 0=best, 10=worst (libmp3lame VBR scale)
PLAYLIST_ARCHIVE=""                       # set to a file path to skip already-downloaded, e.g. "$SCRIPT_DIR/playlist-archive.txt"
CLIP_EXACT_SEEK_WARN_SEC=600              # warn above this many seconds before frame-accurate seek

# --- Logging helper ---
log() {
    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    printf '%s  %s\n' "$ts" "$*" >> "$LOG_FILE"
}

# --- Pretty banner ---
banner() {
    clear
    echo "=============================================="
    echo "        YouTube Downloader (yt-dlp)"
    echo "=============================================="
    echo "  Output : $OUTPUT_DIR"
    echo "=============================================="
}

# --- Build the common yt-dlp flag prefix (everything before the URL).
# Usage: build_ytdlp_args <extra_flags...>
#   $1, $2, ... are extra flags like -f, -o, --download-sections ...
# Echoes one quoted flag per line, suitable for: cmd $(...)
build_ytdlp_args() {
    printf -- '--js-runtimes node:%s\n' "$NODE_RUNTIME"
    printf -- '--no-playlist\n'
    printf -- '--continue\n'
    printf -- '--ignore-errors\n'
    # any extras passed in
    local extra
    for extra in "$@"; do
        printf -- '%s\n' "$extra"
    done
}

# --- Sanitize a string for use as a Windows folder name.
# Strips <>:"/\\|?* and control chars; trims trailing dots/spaces (Windows
# rejects those); collapses whitespace; falls back to "playlist" if empty.
sanitize_folder() {
    local s="$1"
    s="${s//$'\r'/}"
    s="${s//$'\n'/ }"
    # strip Windows-illegal characters
    s="${s//[/}"
    s="${s//]/}"
    s="${s//|/}"
    s="${s//:/}"
    s="${s//;/}"
    s="${s//\?/}"
    s="${s//\*/}"
    s="${s//\"/}"
    s="${s//</}"
    s="${s//>/}"
    s="${s//\\/_}"
    s="${s//\//_}"
    # tabs -> space, collapse runs of whitespace
    s="${s//$'\t'/ }"
    s=$(printf '%s' "$s" | tr -s ' ')
    # trim leading/trailing whitespace
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    # strip trailing dots and spaces (Windows rejects folder names ending in them)
    while [[ "$s" == *[._[:space:]] ]]; do
        s="${s%.}"
        s="${s% }"
        s="${s%_}"
    done
    [ -z "$s" ] && s="playlist"
    printf '%s' "$s"
}
