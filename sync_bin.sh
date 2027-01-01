#!/usr/bin/env bash
#FILE: sync_bin.sh

SRC_DIR="/data/data/com.termux/files/home/storage/shared/DriveSyncFiles/bin"
DEST_DIR="$HOME/bin"

show_help() {
    cat <<EOF
Usage: . $(basename "${BASH_SOURCE[0]}") [OPTIONS]

Syncs regular .sh and .py scripts (excluding symlinks) from DriveSyncFiles to \$HOME/bin.

Actions:
  1. Performs a full alphabetical scan of regular .sh and .py files in \$SRC_DIR and \$DEST_DIR.
  2. Lists new/changed files and loops to let you copy/replace all or individually by array index.
  3. Lists destination files missing from \$SRC_DIR and loops to let you trash all
     or trash individually by array index.

Options:
  -h, --help    Show this help message and exit.
EOF
}

for arg in "$@"; do
    case "$arg" in
        -h|--help)
            show_help
            return 0 2>/dev/null || exit 0
            ;;
    esac
done

clear

mkdir -p "$DEST_DIR"

(
    cd "$DEST_DIR" || exit 1
    pwd

    # 1. Full alphabetical scan of regular .sh and .py files (no symlinks) in SRC_DIR
    mapfile -d '' -t src_files < <(find -P "$SRC_DIR" -maxdepth 1 -type f ! -type l \( -iname "*.sh" -o -iname "*.py" \) -print0 | LC_ALL=C sort -z)

    to_update=()
    unchanged=()

    for strFl in "${src_files[@]}"; do
        baseFl="$(basename "$strFl")"
        if [ -e "$baseFl" ] && [ ! -L "$baseFl" ]; then
            if cmp -s "$strFl" "$baseFl"; then
                unchanged+=("$baseFl")
                chmod +x "$baseFl"
            else
                to_update+=("$strFl")
            fi
        else
            to_update+=("$strFl")
        fi
    done

    echo "=== Full Scan Summary ==="
    echo "Unchanged .sh/.py files: ${#unchanged[@]}"
    echo "New or modified .sh/.py files: ${#to_update[@]}"

    while [ "${#to_update[@]}" -gt 0 ]; do
        echo ""
        echo "=== Files to copy/replace ==="
        for i in "${!to_update[@]}"; do
            baseFl="$(basename "${to_update[$i]}")"
            if [ -e "$baseFl" ] || [ -L "$baseFl" ]; then
                echo "  [$i] $baseFl (changed)"
            else
                echo "  [$i] $baseFl (new)"
            fi
        done

        echo ""
        read -r -p "Copy/replace [a]ll, enter index [0-$(( ${#to_update[@]} - 1 ))], or [q]uit? " rep_ans </dev/tty

        case "$rep_ans" in
            [Aa]|[Aa][Ll][Ll])
                for strFl in "${to_update[@]}"; do
                    baseFl="$(basename "$strFl")"
                    if [ -e "$baseFl" ] || [ -L "$baseFl" ]; then
                        trash -v "$baseFl"
                    fi
                    cp -vf "$strFl" ./
                    chmod -v +x "$baseFl"
                done
                to_update=()
                ;;
            [Qq]|"")
                echo "Done copying/replacing files."
                break
                ;;
            *)
                if [[ "$rep_ans" =~ ^[0-9]+$ ]] && [ "$rep_ans" -ge 0 ] && [ "$rep_ans" -lt "${#to_update[@]}" ]; then
                    strFl="${to_update[$rep_ans]}"
                    baseFl="$(basename "$strFl")"
                    if [ -e "$baseFl" ] || [ -L "$baseFl" ]; then
                        trash -v "$baseFl"
                    fi
                    cp -vf "$strFl" ./
                    chmod -v +x "$baseFl"
                    new_update=()
                    for i in "${!to_update[@]}"; do
                        if [ "$i" -ne "$rep_ans" ]; then
                            new_update+=("${to_update[$i]}")
                        fi
                    done
                    to_update=("${new_update[@]}")
                else
                    echo "Invalid selection: '$rep_ans'"
                fi
                ;;
        esac
    done

    # 2. Full alphabetical scan of regular .sh and .py files (no symlinks) in DEST_DIR missing from SRC_DIR
    mapfile -d '' -t dest_files < <(find -P . -maxdepth 1 -type f ! -type l \( -iname "*.sh" -o -iname "*.py" \) -print0 | LC_ALL=C sort -z)

    missing_files=()
    for dFl in "${dest_files[@]}"; do
        baseFl="$(basename "$dFl")"
        if [ ! -f "$SRC_DIR/$baseFl" ] || [ -L "$SRC_DIR/$baseFl" ]; then
            missing_files+=("$baseFl")
        fi
    done

    # 3. Interactive loop to trash all or select by array index
    while [ "${#missing_files[@]}" -gt 0 ]; do
        echo ""
        echo "=== Destination .sh/.py files missing from source ==="
        for i in "${!missing_files[@]}"; do
            echo "  [$i] ${missing_files[$i]}"
        done

        echo ""
        read -r -p "Trash [a]ll, enter index [0-$(( ${#missing_files[@]} - 1 ))], or [q]uit? " trash_ans </dev/tty

        case "$trash_ans" in
            [Aa]|[Aa][Ll][Ll])
                for mFl in "${missing_files[@]}"; do
                    trash -v "$mFl"
                done
                missing_files=()
                ;;
            [Qq]|"")
                echo "Done with orphan cleanup."
                break
                ;;
            *)
                if [[ "$trash_ans" =~ ^[0-9]+$ ]] && [ "$trash_ans" -ge 0 ] && [ "$trash_ans" -lt "${#missing_files[@]}" ]; then
                    target="${missing_files[$trash_ans]}"
                    trash -v "$target"
                    # Rebuild array without trashed item while preserving alphabetical order
                    new_missing=()
                    for i in "${!missing_files[@]}"; do
                        if [ "$i" -ne "$trash_ans" ]; then
                            new_missing+=("${missing_files[$i]}")
                        fi
                    done
                    missing_files=("${new_missing[@]}")
                else
                    echo "Invalid selection: '$trash_ans'"
                fi
                ;;
        esac
    done
)
