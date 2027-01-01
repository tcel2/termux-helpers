#!/usr/bin/env bash
set -euo pipefail

# Usage: clip_apply.sh [--dry-run] [--yes] [input_file]
DRY_RUN=0
AUTO_YES=0
INPUT_FILE=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_mode_tip() {
    printf 'Tip: Prefer # EDIT: mode (easier and more precise on AI); if it fails, try # PATCH: mode (still easy on AI), or fall back to # FILE: mode (full file), which should always work.\n' >&2
}

print_help() {
    cat <<EOF
Usage: ${0##*/} [OPTIONS] [input_file]

Apply AI-generated code blocks from clipboard, stdin, or a file to the current directory.

Options:
  --dry-run     Validate blocks and target files without modifying anything
  -y, --yes     Auto-confirm overwrites, edits, and patches (skip prompts)
  -h, --help    Show this help message and exit

Arguments:
  input_file    Optional file containing blocks (defaults to stdin or Termux clipboard)

Supported Modes:
  # EDIT: <file>    Search/replace blocks via search_replace.py (preferred: easier & more precise on AI)
  # PATCH: <file>   Unified diff via GNU patch (fallback if EDIT fails; still easy on AI)
  # FILE: <file>    Full or multi-part file write (last resort; should always work)
EOF
}

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        -y|--yes)  AUTO_YES=1 ;;
        -h|--help)
            print_help
            exit 0
            ;;
        *) INPUT_FILE="$arg" ;;
    esac
done

print_mode_tip

get_initial_data() {
    if [[ -n "$INPUT_FILE" ]]; then
        cat "$INPUT_FILE"
    elif [[ ! -t 0 ]]; then
        cat
    elif command -v termux-clipboard-get >/dev/null 2>&1; then
        termux-clipboard-get || true
    fi
}

prompt_paste() {
    printf 'Clipboard empty or has no valid blocks.\n' >&2
    printf 'Paste content below, then press Enter and Ctrl+D:\n' >&2
    cat </dev/tty
}

validate_local_filename() {
    local name="$1"
    if [[ -z "$name" || "$name" == "." || "$name" == ".." || "$name" == */* ]]; then
        printf 'Error: Path traversal or subdirectory rejected (%s). Only current directory files allowed.\n' "$name" >&2
        exit 1
    fi
}

resolve_target_file() {
    local orig="$1"
    if [[ -f "./$orig" && ! -L "./$orig" ]]; then
        printf '%s' "$orig"
        return 0
    fi

    if [[ "$AUTO_YES" -eq 1 || "$DRY_RUN" -eq 1 ]]; then
        printf 'Error: Target file %s not found.\n' "$orig" >&2
        exit 1
    fi

    printf 'Target file "%s" not found in current directory.\n' "$orig" >&2
    local ext=""
    [[ "$orig" == *.* ]] && ext="${orig##*.}"

    local -a candidates=()
    local f=""
    shopt -s nullglob
    if [[ -n "$ext" ]]; then
        for f in ./*."$ext"; do
            f="${f#./}"
            [[ -f "./$f" && ! -L "./$f" ]] && candidates+=("$f")
        done
    fi
    shopt -u nullglob

    if [[ "${#candidates[@]}" -gt 0 ]]; then
        printf 'Files matching .%s in current directory:\n' "$ext" >&2
        for i in "${!candidates[@]}"; do
            printf '  [%d] %s\n' "$((i + 1))" "${candidates[$i]}" >&2
        done
    else
        printf 'No files matching .%s found in current directory.\n' "${ext:-*}" >&2
    fi

    printf 'Select number, type a local filename, or press Enter to skip: ' >&2
    local choice=""
    read -r choice </dev/tty
    [[ -z "$choice" ]] && return 1

    local selected=""
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#candidates[@]} )); then
        selected="${candidates[$((choice - 1))]}"
    else
        selected="$choice"
    fi

    validate_local_filename "$selected"
    if [[ ! -f "./$selected" || -L "./$selected" ]]; then
        printf 'Error: Selected file %s does not exist or is a symlink.\n' "$selected" >&2
        exit 1
    fi
    printf '%s' "$selected"
    return 0
}

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

declare -A FILE_TOTALS
declare -A FILE_SEEN
PATCH_COUNT=0
EDIT_COUNT=0
FOUND_ANY=0

mode=""
cur_name=""
cur_part=0
cur_total=0
buf=""

flush_block() {
    [[ -z "$mode" ]] && return
    while [[ "$buf" == *$'\n\n' ]]; do
        buf="${buf%$'\n'}"
    done
    if [[ "$mode" == "file" ]]; then
        printf '%s' "$buf" > "$TMP_DIR/file_${cur_name}__${cur_part}"
        FILE_TOTALS["$cur_name"]="$cur_total"
        FILE_SEEN["${cur_name}:${cur_part}"]=1
        FOUND_ANY=1
    elif [[ "$mode" == "patch" ]]; then
        PATCH_COUNT=$((PATCH_COUNT + 1))
        printf '%s\n' "$cur_name" > "$TMP_DIR/patch_${PATCH_COUNT}.name"
        printf '%s' "$buf" > "$TMP_DIR/patch_${PATCH_COUNT}.diff"
        FOUND_ANY=1
    elif [[ "$mode" == "edit" ]]; then
        EDIT_COUNT=$((EDIT_COUNT + 1))
        printf '%s\n' "$cur_name" > "$TMP_DIR/edit_${EDIT_COUNT}.name"
        printf '%s' "$buf" > "$TMP_DIR/edit_${EDIT_COUNT}.spec"
        FOUND_ANY=1
    fi
    mode=""
    buf=""
}

parse_data() {
    local data="$1"
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        if [[ "$line" == "Use code with caution." || "$line" =~ ^#[[:space:]]*END_(FILE|PATCH|EDIT)[[:space:]]*$ ]]; then
            flush_block
            continue
        fi
        if [[ -z "$mode" ]]; then
            if [[ "$line" =~ ^#[[:space:]]*FILE:[[:space:]]*([^[:space:]|]+)[[:space:]]*(\|[[:space:]]*PART:[[:space:]]*([0-9]+)/([0-9]+))?[[:space:]]*$ ]]; then
                validate_local_filename "${BASH_REMATCH[1]}"
                mode="file"
                cur_name="${BASH_REMATCH[1]}"
                cur_part="${BASH_REMATCH[3]:-1}"
                cur_total="${BASH_REMATCH[4]:-1}"
                continue
            elif [[ "$line" =~ ^#[[:space:]]*PATCH:[[:space:]]*([^[:space:]]+)[[:space:]]*$ ]]; then
                validate_local_filename "${BASH_REMATCH[1]}"
                mode="patch"
                cur_name="${BASH_REMATCH[1]}"
                continue
            elif [[ "$line" =~ ^#[[:space:]]*EDIT:[[:space:]]*([^[:space:]]+)[[:space:]]*$ ]]; then
                validate_local_filename "${BASH_REMATCH[1]}"
                mode="edit"
                cur_name="${BASH_REMATCH[1]}"
                continue
            fi
        else
            buf+="${line}"$'\n'
        fi
    done <<< "$data"
    flush_block
}

CLIP_DATA="$(get_initial_data)"
parse_data "$CLIP_DATA"

if [[ "$FOUND_ANY" -eq 0 && -z "$INPUT_FILE" && -t 0 ]]; then
    CLIP_DATA="$(prompt_paste)"
    parse_data "$CLIP_DATA"
fi

if [[ "$FOUND_ANY" -eq 0 ]]; then
    printf 'Error: No valid # FILE:, # EDIT:, or # PATCH: blocks found.\n' >&2
    print_mode_tip
    exit 1
fi

confirm_action() {
    local prompt="$1"
    [[ "$AUTO_YES" -eq 1 ]] && return 0
    printf '%s [y/N]: ' "$prompt"
    read -r ans </dev/tty
    [[ "$ans" =~ ^[Yy]$ ]]
}

# Process full/multi-part files
for fname in "${!FILE_TOTALS[@]}"; do
    total="${FILE_TOTALS[$fname]}"
    out_tmp="$TMP_DIR/assembled_${fname}"
    : > "$out_tmp"
    for ((i = 1; i <= total; i++)); do
        if [[ -z "${FILE_SEEN["${fname}:${i}"]:-}" ]]; then
            printf 'Error: Missing part %d/%d for %s\n' "$i" "$total" "$fname" >&2
            exit 1
        fi
        cat "$TMP_DIR/file_${fname}__${i}" >> "$out_tmp"
    done

    if [[ "$DRY_RUN" -eq 1 ]]; then
        printf '[DRY-RUN] Would write %s (%d part(s))\n' "$fname" "$total"
        continue
    fi
    if [[ -L "./$fname" ]]; then
        printf 'Error: Refusing to overwrite symlink %s\n' "$fname" >&2
        exit 1
    fi
    if [[ -e "./$fname" ]] && ! confirm_action "Overwrite existing '$fname'?"; then
        printf 'Skipped %s\n' "$fname"
        continue
    fi
    mv "$out_tmp" "./$fname"
    [[ "$fname" == *.sh || "$fname" == *.py ]] && chmod +x "./$fname"
    printf 'Wrote %s\n' "$fname"
done

# Process # EDIT: blocks via search_replace.py
if [[ "$EDIT_COUNT" -gt 0 ]]; then
    SR_BIN=""
    if [[ -x "$SCRIPT_DIR/search_replace.py" ]]; then
        SR_BIN="$SCRIPT_DIR/search_replace.py"
    elif command -v search_replace.py >/dev/null 2>&1; then
        SR_BIN="$(command -v search_replace.py)"
    else
        printf 'Error: search_replace.py not found in %s or PATH.\n' "$SCRIPT_DIR" >&2
        exit 1
    fi

    for ((e = 1; e <= EDIT_COUNT; e++)); do
        ename="$(<"$TMP_DIR/edit_${e}.name")"
        espec="$TMP_DIR/edit_${e}.spec"
        if ! resolved_name="$(resolve_target_file "$ename")"; then
            printf 'Skipped edit for %s\n' "$ename"
            continue
        fi
        ename="$resolved_name"

        if ! python3 "$SR_BIN" "./$ename" --spec-file "$espec" --dry-run; then
            print_mode_tip
            exit 1
        fi
        if [[ "$DRY_RUN" -eq 1 ]]; then
            printf '[DRY-RUN] Edit valid for %s\n' "$ename"
            continue
        fi
        if ! confirm_action "Apply edit to '$ename'?"; then
            printf 'Skipped edit for %s\n' "$ename"
            continue
        fi
        bak_name="${ename}.$(date +%Y%m%d_%H%M%S).bak"
        cp -p "./$ename" "./$bak_name"
        python3 "$SR_BIN" "./$ename" --spec-file "$espec" --in-place
        printf 'Edited %s (backup: %s)\n' "$ename" "$bak_name"
    done
fi

# Process unified patches
if [[ "$PATCH_COUNT" -gt 0 ]] && ! command -v patch >/dev/null 2>&1; then
    printf 'Error: GNU patch not found. Install it with: pkg install patch\n' >&2
    exit 1
fi

for ((p = 1; p <= PATCH_COUNT; p++)); do
    pname="$(<"$TMP_DIR/patch_${p}.name")"
    pdiff="$TMP_DIR/patch_${p}.diff"
    if ! resolved_name="$(resolve_target_file "$pname")"; then
        printf 'Skipped patch for %s\n' "$pname"
        continue
    fi
    pname="$resolved_name"

    if ! patch --dry-run -p1 --silent "./$pname" < "$pdiff" >/dev/null 2>&1; then
        printf 'Error: Patch dry-run failed for %s\n' "$pname" >&2
        patch --dry-run -p1 "./$pname" < "$pdiff" || true
        print_mode_tip
        exit 1
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
        printf '[DRY-RUN] Patch valid for %s\n' "$pname"
        continue
    fi
    if ! confirm_action "Apply patch to '$pname'?"; then
        printf 'Skipped patch for %s\n' "$pname"
        continue
    fi
    bak_name="${pname}.$(date +%Y%m%d_%H%M%S).bak"
    cp -p "./$pname" "./$bak_name"
    patch -p1 "./$pname" < "$pdiff"
    printf 'Patched %s (backup: %s)\n' "$pname" "$bak_name"
done
