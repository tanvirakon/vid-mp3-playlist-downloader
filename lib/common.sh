#!/usr/bin/env bash
# common.sh — shared config & helpers for the YouTube downloader
# Sourced by ytdlp.sh

# --- Paths (auto-detected from this file's location) ---
# Resolves to the folder ytdlp-menu.sh lives in, regardless of where the
# user cloned the repo. Falls back to the historical install path.
if [ -z "$SCRIPT_DIR" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
YTDLP="$SCRIPT_DIR/yt-dlp.exe"
NODE_RUNTIME="$SCRIPT_DIR/tools/node22/node.exe"
# yt-dlp.exe is a Windows binary, but SCRIPT_DIR comes from `pwd` in Git Bash
# as a Unix-style path (/e/...). MSYS2 auto-converts standalone path args, yet
# the path embedded in --js-runtimes node:<path> is left as-is, so yt-dlp
# cannot find node and prints "No supported JavaScript runtime could be found".
if command -v cygpath >/dev/null 2>&1; then
    NODE_RUNTIME=$(cygpath -w "$NODE_RUNTIME")
fi
PLUGIN_DIR="$SCRIPT_DIR/yt-dlp-plugins"
LOG_FILE="$SCRIPT_DIR/log.txt"

# --- Defaults (edit here if you need to change anything) ---
OUTPUT_DIR="E:/"
DEFAULT_VIDEO_FORMAT="bv*+ba/b"          # best video + best audio, merged (DASH, 4K/1080p60+)
DEFAULT_AUDIO_FORMAT="mp3"                # mp3 / m4a / opus / wav / flac
DEFAULT_AUDIO_QUALITY="0"                 # 0=best, 10=worst (libmp3lame VBR scale)
DEFAULT_IMPERSONATE="chrome"              # browser fingerprint to impersonate (helps with Facebook blocks)
BATCH_DELAY=3                             # seconds to wait between URLs (reduces Facebook rate-limiting); set 0 to disable
PLAYLIST_ARCHIVE=""                       # set to a file path to skip already-downloaded, e.g. "$SCRIPT_DIR/playlist-archive.txt"
CLIP_EXACT_SEEK_WARN_SEC=600              # warn above this many seconds before frame-accurate seek
TITLE_MAX_CHARS=150                       # truncate %(title)s so the full path stays under Windows' 260-char MAX_PATH
COOKIES_FILE="$SCRIPT_DIR/cookies.txt"    # Netscape-format cookies.txt; used if present (see README)
COOKIES_FROM_BROWSER=""                   # fallback: e.g. "edge" / "brave" / "firefox" (browser must be closed)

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

# --- Build cookie/auth flags into global array COOKIE_ARGS.
# Prefer a local Netscape cookies.txt file; fall back to browser extraction
# only if the file is missing and COOKIES_FROM_BROWSER is set.
build_cookie_args() {
    COOKIE_ARGS=()
    if [ -f "$COOKIES_FILE" ]; then
        COOKIE_ARGS=(--cookies "$COOKIES_FILE")
    elif [ -n "$COOKIES_FROM_BROWSER" ]; then
        COOKIE_ARGS=(--cookies-from-browser "$COOKIES_FROM_BROWSER")
    fi
}

# --- Build the common yt-dlp flags (everything before the URL) into a
# global array, YDLP_ARGS. The array keeps each flag/value intact even when
# paths or templates contain spaces (an unquoted `$(...)` would word-split).
# Usage: build_ytdlp_args <extra_flags...>
#   $1, $2, ... are extra flags like -f, -o, --download-sections ...
build_ytdlp_args() {
    build_cookie_args
    YDLP_ARGS=(
        --js-runtimes "node:$NODE_RUNTIME"
        --plugin-dirs "$PLUGIN_DIR"
        --impersonate "$DEFAULT_IMPERSONATE"
        "${COOKIE_ARGS[@]}"
        --no-playlist
        --continue
        --ignore-errors
        "$@"
    )
}

# --- Run yt-dlp and retry on transient Facebook "Cannot parse data" errors.
# Usage: run_ytdlp_with_retry <log_file> <url> <ytdlp_arg>...
# Returns yt-dlp's exit code from the final attempt.
run_ytdlp_with_retry() {
    local tmplog="$1"
    local url="$2"
    shift 2
    local max_attempts=3 attempt=1 delay=5 rc

    while true; do
        "$YTDLP" "$@" "$url" 2>&1 | tee "$tmplog"
        rc=${PIPESTATUS[0]}
        if [ "$rc" -eq 0 ]; then
            return 0
        fi
        if [ "$attempt" -ge "$max_attempts" ]; then
            return "$rc"
        fi
        # Only retry the specific transient Facebook parsing error.
        if grep -q 'Cannot parse data' "$tmplog"; then
            echo
            echo "Facebook parse failed, retrying in ${delay}s (attempt $attempt/$max_attempts)..."
            sleep "$delay"
            attempt=$((attempt + 1))
        else
            return "$rc"
        fi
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

# Pre-compute cookie flags so callers in ytdlp.sh can reuse them directly.
build_cookie_args
