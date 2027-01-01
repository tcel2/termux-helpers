<!-- FILE: AI-Context_ApplyCodeFromClipboard.md -->
# AI-Context: Clipboard-Driven Code Delivery (`clip_apply.sh`)

## Overview
All code, configuration, and documentation updates in this project are delivered inside standard triple-backtick code fences tagged with machine-readable header markers so the user can copy an entire chat response on mobile and apply changes automatically via `clip_apply.sh` in Termux.

---

## Mandatory Code Block Headers & Footers

Every code block intended to create, replace, or modify a file **must** include one of these exact comment headers on **line 1 inside the fence** and its matching end marker on the **final line inside the fence**:

1. **Search/Replace Edits (Default for Existing Files — `search_replace.py`):**
   * Use as the default for surgical edits to existing files.
   * Header format: `# EDIT: <filename>`
   * Body format: One or more sequential `<<<<<<< SEARCH` / `=======` / `>>>>>>> REPLACE` blocks. Include 3–5 surrounding context lines in `SEARCH` so the match is strictly unique (`count == 1`); `search_replace.py` aborts if a block matches `0` or `>1` times.
   * Footer format: `# END_EDIT`
   * Example:
     ```text
     # EDIT: example_script.sh
     <<<<<<< SEARCH
     existing_line_before
     old_line
     existing_line_after
     =======
     existing_line_before
     new_line
     existing_line_after
     >>>>>>> REPLACE
     # END_EDIT
     ```

2. **Full / Multi-Part Files (New Files, Short Files < 80 Lines, or Major Rewrites):**
   * Use when creating a new file, replacing a short file under **80 lines**, or when edits span most of the file.
   * Header format: `# FILE: <filename> | PART: <current>/<total>`
   * Footer format: `# END_FILE`
   * Keep each part strictly under **130 lines** so mobile rendering never truncates or wraps the block.
   * Example: `# FILE: new_module.sh | PART: 1/2` (ending with `# END_FILE`) and `# FILE: new_module.sh | PART: 2/2` (ending with `# END_FILE`)

3. **Unified Diffs (Legacy / Fallback Only):**
   * Supported via `# PATCH: <filename>` followed by `--- a/<filename>` / `+++ b/<filename>` and ending with `# END_PATCH`, but prefer `# EDIT:` or `# FILE:` to avoid line-number offset errors.

- **Flat Local Filenames Only:** `clip_apply.sh` strictly rejects paths containing `/`, `.`, or `..` (subdirectories or path traversal). Always use bare filenames in the current working directory and verify the exact local name before emitting headers—ask first if ambiguous.

---

## Parser & Delivery Rules

* **Single-Block or Sequential Parts:** Never mix multiple different files into one code block; emit separate fenced blocks with their own `# EDIT:`, `# FILE:`, or `# PATCH:` headers.
* **Informational Snippets:** Do **not** put `# EDIT:`, `# FILE:`, `# PATCH:`, or `# END_*` markers on illustrative examples in `"just talk"` mode so `clip_apply.sh` ignores them.
* **No Long ASCII Lines:** Never output 70+ character repeated strings (e.g., `"=========="`); use `printf '%73s\n' '' | tr ' ' '='` instead.
* **Standard Fences Only:** Always use standard triple-backtick fences—never rich-text or writing pads.
* **Permissions:** `clip_apply.sh` automatically sets `chmod +x` on `*.sh` and `*.py` files; configs, data, and `.md` files remain non-executable (`0644`).

---

## Termux Workflow (`clip_apply.sh`)

1. Copy the entire AI response on mobile.
2. In the target project directory in Termux, run (falls back to interactive paste + `Ctrl+D` if clipboard is empty or lacks valid blocks):
   * `./clip_apply.sh --dry-run` (optional preview/validation)
   * `./clip_apply.sh` (prompts before overwriting or editing; creates `<file>.bak` before applying edits or diffs)
3. If an `# EDIT:` or `# PATCH:` target file is missing locally, `clip_apply.sh` lists current-directory files matching its extension so you can pick one interactively.
