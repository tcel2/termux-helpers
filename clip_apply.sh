#!/usr/bin/env bash
set -euo pipefail

# Usage: clip_apply.sh [--dry-run] [--yes] [input_file]
DRY_RUN=0
AUTO_YES=0
INPUT_FILE=""

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        -y|--yes)  AUTO_YES=1 ;;
        -h|--help)
            printf 'Usage: %s [--dry-run] [--yes] [input_file]\n' "${0##*/}"
            exit 0
            ;;
        *) INPUT_FILE="$arg" ;;
    esac
done

get_clipboard() {
    if [[ -n "$INPUT_FILE" ]]; then
        cat "$INPUT_FILE"
    elif [[ ! -t 0 ]]; then
        cat
    elif command -v termux-clipboard-get >/dev/null 2>&1; then
        termux-clipboard-get
    else
        printf 'Error: No input file, stdin, or termux-clipboard-get found.\n' >&2
        exit 1
    fi
}

CLIP_DATA="$(get_clipboard)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

declare -A FILE_TOTALS
declare -A FILE_SEEN
PATCH_COUNT=0
FOUND_ANY=0

mode=""
cur_name=""
cur_part=0
cur_total=0
buf=""

flush_block() {
    [[ -z "$mode" ]] && return
    # Trim trailing blank lines before "Use code with caution."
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
    fi
    mode=""
    buf=""
}

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "$line" == "Use code with caution." ]]; then
        flush_block
        continue
    fi
    if [[ -z "$mode" ]]; then
        if [[ "$line" =~ ^#[[:space:]]*FILE:[[:space:]]*([^[:space:]|]+)[[:space:]]*(\|[[:space:]]*PART:[[:space:]]*([0-9]+)/([0-9]+))?[[:space:]]*$ ]]; then
            mode="file"
            cur_name="${BASH_REMATCH[1]}"
            cur_part="${BASH_REMATCH[3]:-1}"
            cur_total="${BASH_REMATCH[4]:-1}"
            continue
        elif [[ "$line" =~ ^#[[:space:]]*PATCH:[[:space:]]*([^[:space:]]+)[[:space:]]*$ ]]; then
            mode="patch"
            cur_name="${BASH_REMATCH[1]}"
            continue
        fi
    else
        buf+="${line}"$'\n'
    fi
done <<< "$CLIP_DATA"
flush_block

if [[ "$FOUND_ANY" -eq 0 ]]; then
    printf 'No # FILE: or # PATCH: blocks found in clipboard.\n' >&2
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
    if [[ -e "$fname" ]] && ! confirm_action "Overwrite existing '$fname'?"; then
        printf 'Skipped %s\n' "$fname"
        continue
    fi
    mv "$out_tmp" "$fname"
    [[ "$fname" == "wgchk.sh" || "$fname" == "clip_apply.sh" ]] && chmod +x "$fname"
    printf 'Wrote %s\n' "$fname"
done

# Process unified patches
for ((p = 1; p <= PATCH_COUNT; p++)); do
    pname="$(<"$TMP_DIR/patch_${p}.name")"
    pdiff="$TMP_DIR/patch_${p}.diff"
    if [[ ! -f "$pname" ]]; then
        printf 'Error: Target file %s not found for patch.\n' "$pname" >&2
        exit 1
    fi
    if ! patch --dry-run -p1 --silent < "$pdiff" >/dev/null 2>&1; then
        printf 'Error: Patch dry-run failed for %s\n' "$pname" >&2
        patch --dry-run -p1 < "$pdiff" || true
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
    cp -p "$pname" "${pname}.bak"
    patch -p1 < "$pdiff"
    printf 'Patched %s (backup: %s.bak)\n' "$pname" "$pname"
done
