# AI-Context: Clipboard-Driven Code Delivery (`clip_apply.sh`)

## Overview
All code, configuration, and documentation updates in this project are delivered inside standard triple-backtick code fences tagged with machine-readable header markers so the user can copy an entire chat response on mobile and apply changes automatically via `clip_apply.sh` in Termux.

---

## Mandatory First-Line Code Block Headers

Every code block intended to create, replace, or modify a file **must** include one of these exact comment headers on **line 1 inside the fence**:

1. **Unified Diffs (Default for Existing Files):**
   * Use for all edits to existing files (regardless of file size).
   * Header format: `# PATCH: <filename>` followed immediately by `--- a/<filename>` and `+++ b/<filename>`.
   * Example:
     ```diff
     # PATCH: wgchk_libParser.sh
     --- a/wgchk_libParser.sh
     +++ b/wgchk_libParser.sh
     @@ -10,6 +10,7 @@
      existing_line
     +added_line
     ```

2. **Full / Multi-Part Files (New Files or Major Rewrites):**
   * Use when creating a new file or when a diff is larger than replacing the file.
   * Header format: `# FILE: <filename> | PART: <current>/<total>`
   * Keep each part strictly under **130 lines** so mobile rendering never truncates or wraps the block.
   * Example: `# FILE: new_module.sh | PART: 1/2` and `# FILE: new_module.sh | PART: 2/2`

---

## Parser & Delivery Rules

* **Single-Block or Sequential Parts:** Never mix multiple different files into one code block; emit separate fenced blocks with their own `# PATCH:` or `# FILE:` headers.
* **Informational Snippets:** Do **not** put `# FILE:` or `# PATCH:` headers on illustrative examples in `"just talk"` mode so `clip_apply.sh` ignores them.
* **No Long ASCII Lines:** Never output 70+ character repeated strings (e.g., `"=========="`); use `printf '%73s\n' '' | tr ' ' '='` instead.
* **Standard Fences Only:** Always use standard triple-backtick fences—never rich-text or writing pads.
* **Permissions:** `clip_apply.sh` automatically sets `chmod +x` only on `wgchk.sh` and `clip_apply.sh`; all libraries, configs, and `.md` files remain non-executable (`0644`).

---

## Termux Workflow (`clip_apply.sh`)

1. Copy the entire AI response on mobile.
2. In the target project directory in Termux, run:
   * `./clip_apply.sh --dry-run` (optional preview/validation)
   * `./clip_apply.sh` (prompts before overwriting or patching; creates `<file>.bak` before applying diffs)
