#!/usr/bin/env bash
# ytdlp-menu.sh — main CLI menu (Git Bash)
# Phase 1: full video download (best available quality, optional clip)
# Phase 2: audio as MP3
# Phase 4: playlist download
# Phase 5: config.sh defaults, archive, resume, frame-accurate seek

source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

# Sanity checks
if [ ! -x "$YTDLP" ]; then
    echo "ERROR: yt-dlp.exe not found at: $YTDLP"
    read -rp "Press Enter to exit..."
    exit 1
fi
if [ ! -x "$NODE_RUNTIME" ]; then
    echo "ERROR: bundled Node runtime not found at: $NODE_RUNTIME"
    echo "YouTube extraction requires it. See plan.md / re-download tools/node22."
    read -rp "Press Enter to exit..."
    exit 1
fi

main_menu() {
    while true; do
        banner
        echo " 1) Download video (best quality, optional clip)"
        echo " 2) Download audio as MP3 (best quality)"
        echo " 3) Download playlist"
        echo " q) Quit"
        echo "----------------------------------------------"
        read -rp "Select an option: " choice
        case "$choice" in
            1) download_video ;;
            2) download_audio ;;
            3) download_playlist ;;
            q|Q) echo "Bye."; exit 0 ;;
            *) echo "Invalid option."; read -rp "Press Enter..." ;;
        esac
    done
}

download_video() {
    banner
    echo "--- Download video (best available quality) ---"
    echo "Tip: append a clip after the URL ->"
    echo "     <url> 0:4        start at 0:04, rest of video"
    echo "     <url> _ 5:30     from start to 5:30"
    echo "     <url> 0:4 _ 5:30 from 0:04 to 5:30"
    echo "Paste one or more URLs, then press Enter to download  (Ctrl+C to quit):"

    # Collect URLs from bracketed paste blocks. Modern terminals wrap pasted
    # multiline text in ESC[200~ ... ESC[201~ markers; we grab the block up to
    # the close marker, split into lines (stripping CR, from pasted Windows
    # newlines), and append non-empty lines. Outside a paste (or in terminals
    # without bracketed-paste support) we read line by line; a trailing blank
    # line submits the batch. Escape clears the batch and lets you re-paste.
    urls=()
    local P200=$'\e[200~' P201=$'\e[201~'
    local buf="" in_paste=0 line
    while IFS= read -r -N1 -d '' ch; do
        buf+="$ch"

        # Marker detection: `case` with the marker quoted matches it literally
        # anywhere in the buffer ([[ == ]] would treat `[...]` as a glob).
        case "$buf" in
            *"$P200"*) # bracketed-paste OPEN: enter paste mode, drop the marker
                in_paste=1
                buf="${buf##*"$P200"}"
                continue
                ;;
        esac

        case "$buf" in
            *"$P201"*) # bracketed-paste CLOSE: a paste block just finished
                in_paste=0
                buf="${buf%%"$P201"*}"
                # Split the block into lines, strip CR and control chars, drop empties, append.
                while IFS= read -r line; do
                    [ -z "$line" ] && continue
                    line=$(printf '%s' "$line" | tr -d '\r\000-\037')
                    [ -z "$line" ] && continue
                    urls+=("$line")
                done < <(printf '%s\n' "$buf")
                buf=""
                echo "-> ${#urls[@]} URL(s) queued. Press Enter to download, Esc to re-paste."
                continue
                ;;
        esac

        # Outside a paste block: handle line by line.
        if [ "$in_paste" -eq 0 ]; then
            # Escape -> clear the whole batch and re-paste.
            if [ "$buf" = $'\e' ]; then
                urls=()
                echo "Cleared. Paste URLs again, then press Enter to download:"
                buf=""
                continue
            fi
            # End of a line (LF or CR).
            if [ "${buf: -1}" = $'\n' ] || [ "${buf: -1}" = $'\r' ]; then
                line="${buf%?}"          # drop the terminator
                [ "${line: -1}" = $'\r' ] && line="${line%$'\r'}"
                buf=""
                if [ -z "$line" ]; then
                    # Blank line -> submit the batch.
                    [ "${#urls[@]}" -gt 0 ] && break
                    continue
                fi
                # Strip control chars that may have been injected during paste
                line=$(printf '%s' "$line" | tr -d '\000-\037')
                [ -z "$line" ] && continue
                urls+=("$line")
                echo "-> ${#urls[@]} URL(s) queued. Press Enter/blank to finish, Esc to clear."
                continue
            fi
        fi
    done

    # Remove duplicates (preserve order)
    declare -A seen
    unique_urls=()
    for url in "${urls[@]}"; do
        if [[ -z "${seen[$url]}" ]]; then
            seen["$url"]=1
            unique_urls+=("$url")
        fi
    done

    # Exit if no URLs
    if [ ${#unique_urls[@]} -eq 0 ]; then
        echo "No URLs entered."
        read -rp "Press Enter..."
        return
    fi

    # Download loop
    success=0
    failed=0
    total=${#unique_urls[@]}
    failed_urls=()
    for i in "${!unique_urls[@]}"; do
        input="${unique_urls[$i]}"
        # Brief pause between successive URLs to reduce Facebook rate-limiting.
        if [ "$i" -gt 0 ] && [ "$BATCH_DELAY" -gt 0 ]; then
            sleep "$BATCH_DELAY"
        fi
        echo "Downloading $((i+1))/$total: $input"

        parse_section "$input"
        if [ -z "$URL" ]; then
            echo "Invalid URL: $input"
            failed_urls+=("$input")
            ((failed++))
            continue
        fi

        local is_clip=0
        [ -n "$START" ] || [ -n "$END" ] && is_clip=1

        echo
        [ -n "$SECTION_MSG" ] && echo "$SECTION_MSG"
        echo "Starting download to $OUTPUT_DIR ..."
        echo

        if [ "$is_clip" -eq 0 ]; then
            # ---- Full video: direct yt-dlp download (live progress) ---
            local tmplog
            tmplog=$(mktemp 2>/dev/null || echo "$SCRIPT_DIR/.lastrun.log")
            build_ytdlp_args \
                --windows-filenames \
                --restrict-filenames \
                -f "$DEFAULT_VIDEO_FORMAT" \
                -o "$OUTPUT_DIR%(title).${TITLE_MAX_CHARS}s [%(id)s].%(ext)s"
            run_ytdlp_with_retry "$tmplog" "$URL" "${YDLP_ARGS[@]}"
            rc=$?
            if [ "$rc" -ne 0 ]; then
                log "FAIL video  $URL (rc=$rc)"
                echo; echo "Download failed (exit code $rc). Check the URL."
                failed_urls+=("$URL")
                ((failed++))
            else
                log "OK   video  $URL"
                echo; echo "Download finished. File saved to $OUTPUT_DIR"
                ((success++))
            fi
        else

        # ---- Clip (reliable method) ---
        # yt-dlp currently IGNORES the START bound of --download-sections, and
        # ffmpeg cannot fetch YouTube's signed URLs directly (403). So we:
        #   1) yt-dlp --download-sections "*00:00:00-END" -> downloads 0..END
        #   2) ffmpeg trims the head locally (frame-accurate seek when feasible)
        # We use a FIXED simple source path we control (no filename-encoding
        # mismatches with ffmpeg), and a yt-dlp --print for the neat name.
        local tmplog end_arg src final start_sec end_sec dur_sec outname
        end_arg="${END:-99:59:59}"
        tmplog=$(mktemp 2>/dev/null || echo "$SCRIPT_DIR/.lastrun.log")
        src="E:/.__clip_src.%(ext)s"
        final="E:/.__clip_final.mp4"

        build_ytdlp_args \
            --download-sections "*00:00:00-${end_arg}" \
            -f "$DEFAULT_VIDEO_FORMAT" \
            -o "$src"
        run_ytdlp_with_retry "$tmplog" "$URL" "${YDLP_ARGS[@]}"
        rc=$?

        if [ "$rc" -ne 0 ]; then
            log "FAIL clip  $URL (rc=$rc)"
            echo; echo "Download failed (exit code $rc). Check the URL / timestamps."
            rm -f "E:/.__clip_src".* "E:/.__clip_final".*
            failed_urls+=("$URL")
            ((failed++))
            continue
        fi

        # Resolve the real merged source file (webm/mkv) and the neat output name
        src=$(ls -t "E:/.__clip_src".* 2>/dev/null | grep -vE '\.(part|f[0-9]+)$' | head -1)
        outname=$("$YTDLP" --js-runtimes "node:$NODE_RUNTIME" \
            --plugin-dirs "$PLUGIN_DIR" \
            --impersonate "$DEFAULT_IMPERSONATE" \
            "${COOKIE_ARGS[@]}" \
            --windows-filenames \
            --print "filename" -o "$OUTPUT_DIR%(title).${TITLE_MAX_CHARS}s [%(id)s].%(ext)s" \
            --no-playlist \
            -- "$URL" 2>/dev/null)
        
        # Windows-filename: replace U+2556 (╖) and U+FF5C (|) and other illegal chars with underscore
        if [ -n "$outname" ]; then
            # Remove specific Unicode illegal characters
            safe_name=$(echo "$outname" | tr -d '╖')
            safe_name=$(echo "$safe_name" | tr -d '|')
            # Replace Windows-illegal characters with underscore
            safe_name=$(echo "$safe_name" | sed 's/[<>:"\\/|?*]/_/g')
            # Remove trailing dots and spaces (Windows rejects folder names ending in them)
            safe_name=$(echo "$safe_name" | sed 's/\.[.]*//; s/[.]$//')
            safe_name=$(echo "$safe_name" | sed 's/[[:space:]]*$//')
            safe_name="${safe_name}"
            outname="${safe_name}"
        fi
        [ -z "$src" ] && src=$(ls -t "E:/.__clip_src".* 2>/dev/null | head -1)

        if [ -z "$src" ] || [ ! -f "$src" ]; then
            log "FAIL clip  $URL (source not found)"
            echo; echo "Clip source not found after download."
            rm -f "E:/.__clip_src".* "E:/.__clip_final".*
            failed_urls+=("$URL")
            ((failed++))
            continue
        fi

        if [ -n "$START" ]; then
            if command -v ffmpeg >/dev/null 2>&1; then
                start_sec=$(ts_to_sec "$START")
                if [ -n "$END" ]; then
                    end_sec=$(ts_to_sec "$END")
                    dur_sec=$(( end_sec - start_sec ))
                else
                    dur_sec=999999   # to end of source
                fi
                # Frame-accurate seek: -ss AFTER -i (decodes from 0 then seeks).
                # Fast on short clips; slow on long ones (re-decodes the head).
                if [ "$dur_sec" -gt "$CLIP_EXACT_SEEK_WARN_SEC" ] && [ "$dur_sec" -lt 999999 ]; then
                    echo
                    echo "Note: clip is ~$(( dur_sec / 60 )) min. Frame-accurate seek will"
                    echo "      re-decode the head, which is slow. (Keyframe seek would be"
                    echo "      faster but lands on the nearest keyframe.)"
                    read -rp "      Continue with exact seek? [Y/n] " ans
                    case "${ans:-Y}" in
                        n|N) echo "Aborted."; rm -f "$src" "E:/.__clip_src".* "E:/.__clip_final".*
                              failed_urls+=("$URL")
                              ((failed++))
                              continue ;;
                    esac
                fi
                echo; echo "Trimming clip head (ffmpeg, exact seek)..."
                ffmpeg -y -nostdin -i "$src" -ss "$START" -t "$dur_sec" \
                    -c:v libx264 -crf 18 -c:a aac -movflags +faststart "$final"
                rm -f "$src" "E:/.__clip_src".*
                if [ -n "$outname" ] && [ -f "$final" ]; then
                    mv -f "$final" "$outname" 2>/dev/null && final="$outname"
                fi
            else
                echo "WARNING: ffmpeg not found; clip kept as 0..end."
                final="$src"
            fi
        else
            # end-only: the 0..END source is already the clip
            if [ -n "$outname" ]; then
                mv -f "$src" "$outname" 2>/dev/null && final="$outname" || final="$src"
            else
                final="$src"
            fi
            rm -f "E:/.__clip_src".*
        fi

        if [ -n "$final" ] && [ -f "$final" ] && command -v ffprobe >/dev/null 2>&1; then
            local dur
            dur=$(ffprobe -v error -show_entries format=duration \
                -of default=noprint_wrappers=1:nokey=1 "$final")
            if [ -n "$dur" ]; then
                printf 'Total length : %s\n' "$(printf '%02d:%02d:%02d' $(( ${dur%.*} / 3600 )) $(( (${dur%.*} % 3600) / 60 )) $(( ${dur%.*} % 60 )) )"
            fi
            echo "Saved        : $final"
        fi
        log "OK   clip   $URL ${SECTION_MSG}"
        echo
        echo "Download finished. File saved to $OUTPUT_DIR"
        ((success++))
        continue
        fi
    done

    # Summary
    echo "Finished. $success/$total succeeded, $failed failed."
    if [ $failed -gt 0 ]; then
        echo "Failed URLs:"
        for url in "${failed_urls[@]}"; do
            echo "  - $url"
        done
    fi
    read -rp "Press Enter to return to menu..."
}

# Parse "URL [START] [_ END]" / "URL [_ END]" / "URL [START]".
# Sets globals:
#   URL          - the video url
#   START/END    - normalized HH:MM:SS (empty if not given)
#   SECTION_MSG  - human readable description (empty if no clip)
parse_section() {
    local input="$1"
    local -a parts
    read -ra parts <<< "$input"
    URL="${parts[0]}"
    local start="" end="" i seen=0
    for ((i = 1; i < ${#parts[@]}; i++)); do
        if [ "${parts[i]}" = "_" ]; then
            seen=1
        elif [ "$seen" -eq 0 ]; then
            start="${parts[i]}"
        else
            end="${parts[i]}"
        fi
    done
    START=""; END=""; SECTION_MSG=""
    [ -n "$start" ] && START=$(normalize_ts "$start")
    [ -n "$end" ] && END=$(normalize_ts "$end")
    if [ -z "$START" ] && [ -z "$END" ]; then
        return
    fi
    if [ -n "$START" ] && [ -n "$END" ]; then
        SECTION_MSG="Clip: ${START} -> ${END}"
    elif [ -n "$START" ]; then
        SECTION_MSG="Clip: ${START} -> end"
    else
        SECTION_MSG="Clip: start -> ${END}"
    fi
}

# Convert HH:MM:SS (or MM:SS / SS) to total seconds.
ts_to_sec() {
    local t="$1"
    local -a p
    IFS=':' read -ra p <<< "$t"
    local h=0 m=0 s=0
    case ${#p[@]} in
        1) s=${p[0]} ;;
        2) m=${p[0]}; s=${p[1]} ;;
        3) h=${p[0]}; m=${p[1]}; s=${p[2]} ;;
    esac
    s=${s%%.*}
    echo $(( h * 3600 + m * 60 + s ))
}

# Normalize a timestamp (SS / MM:SS / HH:MM:SS, optional .frac) to HH:MM:SS.
normalize_ts() {
    local t="$1"
    local -a p
    IFS=':' read -ra p <<< "$t"
    local h=0 m=0 s=0
    case ${#p[@]} in
        1) s=${p[0]} ;;
        2) m=${p[0]}; s=${p[1]} ;;
        3) h=${p[0]}; m=${p[1]}; s=${p[2]} ;;
        *) echo "$t"; return ;;
    esac
    s=${s%%.*}
    local total=$(( h * 3600 + m * 60 + s ))
    printf '%02d:%02d:%02d' $(( total / 3600 )) $(( (total % 3600) / 60 )) $(( total % 60 ))
}

download_audio() {
    banner
    echo "--- Download audio as $DEFAULT_AUDIO_FORMAT (quality $DEFAULT_AUDIO_QUALITY) ---"
    read -rp "Paste YouTube URL: " url

    if [ -z "$url" ]; then
        echo "No URL entered."
        read -rp "Press Enter..."
        return
    fi

    echo
    echo "Extracting $DEFAULT_AUDIO_FORMAT to $OUTPUT_DIR ..."
    echo

    local out
    out=$("$YTDLP" \
        --js-runtimes "node:$NODE_RUNTIME" \
        --plugin-dirs "$PLUGIN_DIR" \
        --impersonate "$DEFAULT_IMPERSONATE" \
        "${COOKIE_ARGS[@]}" \
        --windows-filenames \
        --restrict-filenames \
        -x --audio-format "$DEFAULT_AUDIO_FORMAT" --audio-quality "$DEFAULT_AUDIO_QUALITY" \
        -o "$OUTPUT_DIR%(title)s [%(id)s].%(ext)s" \
        --no-playlist \
        --continue \
        --ignore-errors \
        "$url" 2>&1)
    rc=$?
    echo "$out" | tail -8

    if [ "$rc" -eq 0 ]; then
        log "OK   audio  $url"
        local ext="$DEFAULT_AUDIO_FORMAT" file
        file=$(echo "$out" | grep -oP 'ExtractAudio\] Destination: \K.*\.'"$ext" | tail -1)
        [ -z "$file" ] && file=$(echo "$out" | grep -oP '[A-Za-z]:\\.*\.'"$ext" | tail -1)
        if [ -n "$file" ] && command -v ffprobe >/dev/null 2>&1; then
            local dur
            dur=$(ffprobe -v error -show_entries format=duration \
                -of default=noprint_wrappers=1:nokey=1 "$file")
            if [ -n "$dur" ]; then
                printf 'Total length : %s\n' "$(printf '%02d:%02d:%02d' $(( ${dur%.*} / 3600 )) $(( (${dur%.*} % 3600) / 60 )) $(( ${dur%.*} % 60 )) )"
            fi
            echo "Saved        : $file"
        fi
        echo
        echo "Download finished. $DEFAULT_AUDIO_FORMAT saved to $OUTPUT_DIR"
    else
        log "FAIL audio  $url (rc=$rc)"
        echo
        echo "Download failed (exit code $rc). Check the URL."
    fi
    read -rp "Press Enter to return to menu..."
}

download_playlist() {
    banner
    echo "--- Download playlist ---"
    read -rp "Paste playlist URL: " url

    if [ -z "$url" ]; then
        echo "No URL entered."
        read -rp "Press Enter..."
        return
    fi

    # Count items in the playlist (and grab title for folder name).
    echo
    echo "Fetching playlist info..."
    local pl_title pl_count
    pl_title=$("$YTDLP" --js-runtimes "node:$NODE_RUNTIME" \
        --plugin-dirs "$PLUGIN_DIR" \
        --impersonate "$DEFAULT_IMPERSONATE" \
        "${COOKIE_ARGS[@]}" \
        --flat-playlist --print "%(playlist_title)s" --no-warnings \
        -- "$url" 2>/dev/null | head -1)
    pl_count=$("$YTDLP" --js-runtimes "node:$NODE_RUNTIME" \
        --plugin-dirs "$PLUGIN_DIR" \
        --impersonate "$DEFAULT_IMPERSONATE" \
        "${COOKIE_ARGS[@]}" \
        --flat-playlist --print "%(playlist_index)s" --no-warnings \
        -- "$url" 2>/dev/null | grep -cE '^[0-9]+$')

    if [ -z "$pl_count" ] || [ "$pl_count" -eq 0 ]; then
        log "FAIL playlist  $url (could not fetch playlist info)"
        echo "Could not fetch playlist info. Check the URL."
        read -rp "Press Enter to return to menu..."
        return
    fi

    pl_title=$(sanitize_folder "${pl_title:-playlist}")
    echo "Playlist: $pl_title  ($pl_count items)"

    echo
    echo "Choose what to download:"
    echo " a) All items"
    echo " r) Index range (e.g. 1-5, 10-20)"
    echo " s) Single item (by index)"
    read -rp "Choice [a/r/s]: " which
    case "$which" in
        a|A) PL_RANGE="" ;;
        r|R) read -rp "Range (e.g. 1-5): " PL_RANGE ;;
        s|S) read -rp "Item index (e.g. 3): " PL_RANGE="$PL_RANGE" ;;
        *)   echo "Invalid choice."; read -rp "Press Enter..."; return ;;
    esac
    if [ "$which" = "s" ] || [ "$which" = "S" ]; then
        read -rp "Item index (e.g. 3): " idx
        PL_RANGE="$idx"
    fi

    # Output dir: E:\<playlist_title>\
    local outdir="$OUTPUT_DIR${pl_title}/"
    mkdir -p "$outdir" 2>/dev/null
    echo
    echo "Saving to: $outdir"

    # Build common args (js runtime, archive, continue)
    local -a common_args
    common_args=(
        --js-runtimes "node:$NODE_RUNTIME"
        --plugin-dirs "$PLUGIN_DIR"
        --impersonate "$DEFAULT_IMPERSONATE"
        "${COOKIE_ARGS[@]}"
        --yes-playlist
        --continue
        --ignore-errors
        -f "$DEFAULT_VIDEO_FORMAT"
        -o "${outdir}%(playlist_index)02d - %(title)s [%(id)s].%(ext)s"
    )
    if [ -n "$PLAYLIST_ARCHIVE" ]; then
        common_args+=( --download-archive "$PLAYLIST_ARCHIVE" )
    fi

    # Item selection
    local -a item_args
    if [ -n "$PL_RANGE" ]; then
        # yt-dlp uses --playlist-items 1-5 / --playlist-items 3
        item_args=( --playlist-items "$PL_RANGE" )
    fi

    local tmplog
    tmplog=$(mktemp 2>/dev/null || echo "$SCRIPT_DIR/.lastrun.log")
    echo
    echo "Starting playlist download (sequential, $pl_count items)..."
    echo
    "$YTDLP" "${common_args[@]}" "${item_args[@]}" "$url" 2>&1 | tee "$tmplog"
    rc=${PIPESTATUS[0]}

    if [ "$rc" -eq 0 ]; then
        log "OK   playlist  $url  ($pl_count items, range='${PL_RANGE:-all}')"
        echo
        echo "Playlist finished. Files saved to $outdir"
    else
        log "WARN playlist $url  (rc=$rc, --ignore-errors kept going)"
        echo
        echo "Playlist finished with errors (rc=$rc). Some items may have failed;"
        echo "the rest are in $outdir. See the log above."
    fi
    read -rp "Press Enter to return to menu..."
}

main_menu
