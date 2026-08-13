# Design: Bracketed-Paste URL Submission for Video Downloads

**Date:** 2026-08-13
**Status:** Approved
**Scope:** `download_video` in `ytdlp-menu.sh`

## Problem

Currently the video-download flow makes the user paste each URL on its own line and
then type the literal word `done` followed by Enter to start the download. The user
wants to instead paste one or more URLs and press a single Enter to begin.

## Terminal Reality Constraint

A terminal cannot distinguish Shift+Enter from a plain Enter — both send the same
carriage-return byte. Therefore we cannot literally use "Shift+Enter = newline" and
"Enter = submit". Instead we use **bracketed paste**: modern terminals wrap pasted
text in hidden control markers at the start (CSI `200~`) and end (CSI `201~`). This
gives a reliable "the paste ended here" signal, decoupled from the line-based Enter key.

## Design

Replace the URL-collection loop inside `download_video` (currently lines 49-58) with
a raw-stdin reader that:

1. Prompts: `Paste one or more URLs, then press Enter to download  (Ctrl+C to quit)`.
2. Reads raw stdin byte-by-byte, accumulating a buffer.
3. Detects a bracketed-paste block open and close. When a close marker arrives,
   the collected text is split into lines (with CR bytes `\r` stripped so pasted
   Windows newlines don't corrupt entries), each non-empty line is appended to the
   `urls` array, and a `→ N URL(s) ready` count is printed.
4. After a paste block, waits for a bare Enter to **submit**, or Escape to **clear
   and re-paste**, or Ctrl+C to **abort** (propagates naturally, returning to the menu).
5. **Fallback:** if no paste marker has ever appeared (older/unsupported terminals,
   plain `cmd`/winpty), retains the previous per-line behavior where a lone empty
   line submits, so nothing breaks.

## Unchanged Behavior

- `parse_section` (clip syntax like `url 0:4 _ 5:30`) is reused untouched; clip
  lines pass through the collection loop as opaque strings.
- Deduplication (`seen` array) and the download loop retain their existing logic.
- `download_audio` and `download_playlist` already read a single line and are not
  modified.

## Edge Cases

- Paste of a single URL.
- Paste of many URLs.
- Paste of clip-syntax lines alongside plain URLs.
- CRLF line endings stripped.
- Merge of consecutive paste blocks (accumulates into one batch).
- Duplicate URLs still deduped.
- Ctrl+C cancels; Escape clears and allows re-paste; no-paste-marker terminal uses
  the blank-line fallback.

## Testing

Run the script in Git Bash (mintty):
- Paste a single URL, press Enter → downloads.
- Paste multiple URLs, press Enter → each downloaded.
- Paste a clip-syntax line, press Enter → clip path as before.
- Ctrl+C cancels to menu.
- Escape clears the batch and lets you re-paste.
- Confirm the no-paste-marker fallback (blank-line submit) still works.