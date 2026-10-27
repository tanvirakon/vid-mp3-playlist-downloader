# Remove Passcode Prompt & Cookie Support — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the Zoom passcode prompt and all cookie handling from the yt-dlp downloader menu.

**Architecture:** This is a Git Bash CLI that sources `lib/common.sh` for config and shared helpers, then runs `yt-dlp.exe` with flags assembled into arrays in `ytdlp.sh`. The change strips the two related feature verticals (video-password and cookies) — the config vars, the helper functions that build flag arrays, the flag expansions in each download flow, and the on-disk cookie files, with README/.gitignore cleaned up to match.

**Tech Stack:** Bash (Git Bash on Windows), yt-dlp.

**Spec:** `docs/superpowers/specs/` — see the agreed design in this session: remove passcode prompt entirely; remove cookies entirely (code + `cookies.txt`, `cookies.txt.example`, `zoom_cookies.txt`); keep Facebook resilience (`--impersonate chrome`, `Cannot parse data` retry, `BATCH_DELAY`); keep `E:/` output and current failure UX.

## Global Constraints

- Keep `--impersonate chrome`, the `run_ytdlp_with_retry` "Cannot parse data" retry, and `BATCH_DELAY` untouched.
- Keep `OUTPUT_DIR="E:/"` and the existing failure/summary UX.
- Files deleted: `cookies.txt`, `cookies.txt.example`, `zoom_cookies.txt`. No replacement files.
- `build_ytdlp_args` keeps its signature `build_ytdlp_args <extra_flags...>` and must no longer reference cookie or password arrays.
- Every reference to the removed variables/functions must be gone by the end — bash fails at runtime on an undefined function call, so leftovers are a hard error, not cosmetic.

## Review Focus

- **Removed-symbol leftovers:** any remaining call to `build_cookie_args`/`build_video_password_args` or expansion of `${COOKIE_ARGS[@]}`/`${VIDEO_PASS_ARGS[@]}` would make the script error at runtime. Each task greps the whole tree to prove none remain.
- **Balanced arg arrays:** removing the two array expansions from `YDLP_ARGS` and the audio/playlist command lists must leave syntactically valid arrays; `bash -n` catches malformed syntax.
- **Deleted-file references:** README and `.gitignore` must not point at `cookies.txt` / `zoom_cookies.txt` / `.example` after the files are gone.
- **Public YouTube still works without cookies:** the audio/video/playlist `yt-dlp` invocations keep all non-cookie flags (`--js-runtimes`, `--plugin-dirs`, `--impersonate`, `--windows-filenames`, `-x`, `--audio-format`, etc.) intact.

---

### Task 1: Strip passcode support from `lib/common.sh`

**Files:**
- Modify: `lib/common.sh:35` (config var), `lib/common.sh:66-73` (helper), `lib/common.sh:82` (call), `lib/common.sh:88` (array expansion), `lib/common.sh:164` (precompute)

**Interfaces:**
- Consumes: nothing.
- Produces: the function `build_video_password_args` and the array `VIDEO_PASS_ARGS` no longer exist anywhere in the tree; `build_ytdlp_args` no longer references them.

- [ ] **Step 1: Remove the `VIDEO_PASSWORD` config variable**

Delete line 35 in `lib/common.sh` (`VIDEO_PASSWORD="..."` + its comment).

- [ ] **Step 2: Remove the `build_video_password_args` function**

Delete lines 66-73 (`# Build video-password flag...` comment and the whole function).

- [ ] **Step 3: Remove the call and array expansion in `build_ytdlp_args`**

In `lib/common.sh`, delete the `build_video_password_args` call (line 82) and the `"${VIDEO_PASS_ARGS[@]}"` line (line 88).

- [ ] **Step 4: Remove the precompute call at the bottom**

Delete line 164 (`build_video_password_args`).

- [ ] **Step 5: Verify no passcode references remain and syntax is clean**

Run:
```bash
cd "E:/code i write/yt dlp video download"
grep -rn "VIDEO_PASS_ARGS\|build_video_password_args\|VIDEO_PASSWORD\|video-password\|Video passcode" ytdlp.sh lib/ README.md
bash -n lib/common.sh
```
Expected: first grep prints nothing; `bash -n` exits 0.

- [ ] **Step 6: Commit**

```bash
git add lib/common.sh
git commit -m "refactor: remove video password plumbing from common.sh"
```

---

### Task 2: Strip cookie support from `lib/common.sh`

**Files:**
- Modify: `lib/common.sh:33-34` (config vars), `lib/common.sh:54-64` (helper), `lib/common.sh:81` (call), `lib/common.sh:87` (array expansion), `lib/common.sh:163` (precompute)

**Interfaces:**
- Consumes: Task 1 already removed the password columns from `YDLP_ARGS`.
- Produces: the function `build_cookie_args` and the array `COOKIE_ARGS` no longer exist; `build_ytdlp_args` builds `YDLP_ARGS` from only js-runtimes/plugin-dirs/impersonate plus the extra flags.

- [ ] **Step 1: Remove `COOKIES_FILE` and `COOKIES_FROM_BROWSER` config vars**

Delete lines 33-34 in `lib/common.sh`.

- [ ] **Step 2: Remove the `build_cookie_args` function**

Delete lines 54-64 (`# Build cookie/auth flags...` comment and the whole function).

- [ ] **Step 3: Remove the call and array expansion in `build_ytdlp_args`**

Delete the `build_cookie_args` call (line 81) and the `"${COOKIE_ARGS[@]}"` line (line 87).

- [ ] **Step 4: Remove the precompute call at the bottom**

Delete line 163 (`build_cookie_args`).

- [ ] **Step 5: Verify no cookie references remain and `YDLP_ARGS` is valid**

Run:
```bash
cd "E:/code i write/yt dlp video download"
grep -rn "COOKIE_ARGS\|build_cookie_args\|COOKIES_FILE\|COOKIES_FROM_BROWSER\|--cookies" ytdlp.sh lib/ README.md
bash -n lib/common.sh
```
Expected: first grep prints nothing (README pass is addressed in Task 4); `bash -n` exits 0.

- [ ] **Step 6: Commit**

```bash
git add lib/common.sh
git commit -m "refactor: remove cookie support from common.sh"
```

---

### Task 3: Remove passcode prompts and cookie references from `ytdlp.sh`

**Files:**
- Modify: `ytdlp.sh:138-141` (video passcode prompt), `ytdlp.sh:229-230` (clip outname flags), `ytdlp.sh:411-414` (audio passcode prompt), `ytdlp.sh:425-426` (audio flags), `ytdlp.sh:480,486,529` (playlist cookie flags)

**Interfaces:**
- Consumes: `build_ytdlp_args` (no cookie/password flags), from Tasks 1-2.
- Produces: `download_video`, `download_audio`, `download_playlist` run with no `--video-password` and no `--cookies`/`--cookies-from-browser`.

- [ ] **Step 1: Remove the video passcode prompt block**

In `download_video`, delete lines 138-141 (the `VIDEO_PASSWORD=""`, the `read -rsp "Video passcode..."`, the `echo`, and `build_video_password_args`).

- [ ] **Step 2: Remove cookie/password flags from the clip `outname` invocation**

In the clip `outname` `yt-dlp --print` block, delete the `"${COOKIE_ARGS[@]}"` line (line 229) and the `"${VIDEO_PASS_ARGS[@]}"` line (line 230).

- [ ] **Step 3: Remove the audio passcode prompt block**

In `download_audio`, delete lines 411-414 (the `VIDEO_PASSWORD=""`, the `read -rsp "Video passcode..."`, the `echo`, and `build_video_password_args`).

- [ ] **Step 4: Remove cookie/password flags from the audio invocation**

In `download_audio`, delete the `"${COOKIE_ARGS[@]}"` line (line 425) and the `"${VIDEO_PASS_ARGS[@]}"` line (line 426).

- [ ] **Step 5: Remove cookie flags from the playlist invocations**

In `download_playlist`, delete the `"${COOKIE_ARGS[@]}"` occurrences at lines 480, 486, and 529.

- [ ] **Step 6: Verify syntax and that no removed symbols remain anywhere**

Run:
```bash
cd "E:/code i write/yt dlp video download"
bash -n ytdlp.sh
grep -rn "VIDEO_PASS_ARGS\|build_video_password_args\|VIDEO_PASSWORD\|video-password\|Video passcode\|COOKIE_ARGS\|build_cookie_args\|COOKIES_FILE\|COOKIES_FROM_BROWSER\|--cookies" ytdlp.sh lib/common.sh
```
Expected: `bash -n` exits 0; the grep on `ytdlp.sh` and `lib/common.sh` prints nothing.

- [ ] **Step 7: Smoke-check the helpers load**

Run:
```bash
cd "E:/code i write/yt dlp video download"
bash -c 'source lib/common.sh; build_ytdlp_args -f test -o out; declare -p YDLP_ARGS'
```
Expected: prints a `YDLP_ARGS` array containing `--js-runtimes`, `--plugin-dirs`, `--impersonate`, `-f`, `-o` and no `--cookies`/`--video-password`.

- [ ] **Step 8: Commit**

```bash
git add ytdlp.sh
git commit -m "refactor: drop passcode prompt and cookie flags from download flows"
```

---

### Task 4: Delete cookie files and update README + `.gitignore`

**Files:**
- Delete: `cookies.txt`, `cookies.txt.example`, `zoom_cookies.txt`
- Modify: `.gitignore`, `README.md`

**Interfaces:**
- Consumes: nothing new.
- Produces: no cookie or passcode references in any tracked file; repo clean of session-cookie files.

- [ ] **Step 1: Delete the cookie files**

Run:
```bash
cd "E:/code i write/yt dlp video download"
rm -f cookies.txt cookies.txt.example zoom_cookies.txt
```

- [ ] **Step 2: Remove the `cookies.txt` entry from `.gitignore`**

Delete the `cookies.txt` line and its surrounding comment in `.gitignore`.

- [ ] **Step 3: Update `README.md`**

Remove:
- The PowerShell bullet in Troubleshooting about exporting Facebook cookies (lines ~145-148).
- The "Zoom recording asks for passcode" bullet in Troubleshooting (lines ~149-153).
- The Notes section bullet about `cookies.txt` (lines ~170-173), and any remaining `cookies.txt` / `.example` mentions.

- [ ] **Step 4: Verify no tracked references to deleted files remain**

Run:
```bash
cd "E:/code i write/yt dlp video download"
grep -rn "cookies\.txt\|zoom_cookies\|cookies-from-browser\|Video passcode\|video-password\|--cookies" README.md .gitignore
```
Expected: prints nothing.

- [ ] **Step 5: Verify the full tree is clean**

Run:
```bash
cd "E:/code i write/yt dlp video download"
grep -rn "cookies\|COOKIE\|VIDEO_PASSWORD\|video-password\|Video passcode\|passcode" ytdlp.sh lib/ README.md .gitignore
git status
```
Expected: only the `BATCH_DELAY`/impersonate "Facebook" notes in README may remain (those are intentional). `git status` shows no untracked cookie files.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "chore: remove cookie files; clean README and gitignore"
```

---

### Task 5: End-to-end verification

**Files:** none (verification only).

**Interfaces:** consumes the finished Tasks 1-4.

- [ ] **Step 1: Bash syntax check across scripts**

Run:
```bash
cd "E:/code i write/yt dlp video download"
bash -n ytdlp.sh lib/common.sh
```
Expected: exit 0 for both.

- [ ] **Step 2: Confirm no removed symbols remain anywhere**

Run:
```bash
cd "E:/code i write/yt dlp video download"
grep -rn "build_cookie_args\|build_video_password_args\|COOKIE_ARGS\|VIDEO_PASS_ARGS\|--cookies\|--video-password\|cookies\.txt\|zoom_cookies\|Video passcode" --include=*.sh --include=*.md . 
```
Expected: prints nothing.

- [ ] **Step 3: Verify no cookie/passcode args leak into a built command**

Run:
```bash
cd "E:/code i write/yt dlp video download"
bash -c 'source lib/common.sh; build_ytdlp_args -f foo -o bar; echo "${YDLP_ARGS[@]}"'
```
Expected: output contains `--js-runtimes`, `--plugin-dirs`, `--impersonate`, `-f foo`, `-o bar` and does **not** contain `--cookies`, `--cookies-from-browser`, or `--video-password`.

- [ ] **Step 4: Manual smoke of the menu flow**

Run `bash ytdlp.sh`, choose option 2 (audio) but exit at the URL prompt (`Ctrl+C`). Confirm: the menu no longer asks "Video passcode (Zoom etc., Enter if none)".

Expected: no passcode prompt appears.