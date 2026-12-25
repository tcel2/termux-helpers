#!/data/data/com.termux/files/usr/bin/bash
# cdc.sh - Quick single-key path chooser for Termux
# Run with: . cdc.sh [optional_key]

CDC_DB="$HOME/.cdc_paths"
touch "$CDC_DB"

# Available single-key slots (0-9, then b-z excluding reserved keys a, d, q)
SLOTS=(0 1 2 3 4 5 6 7 8 9 b c e f g h i j k l m n o p r s t u v w x y z)
MAX_SLOTS=${#SLOTS[@]}

# Auto-cleanup: load paths and keep only directories that still exist
valid_paths=()
cleaned=0
while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && continue
    if [ -d "$line" ]; then
        valid_paths+=("$line")
    else
        cleaned=$((cleaned + 1))
    fi
done < "$CDC_DB"

# Rewrite DB if any missing directories were pruned
if [ "$cleaned" -gt 0 ]; then
    if [ ${#valid_paths[@]} -gt 0 ]; then
        printf "%s\n" "${valid_paths[@]}" > "$CDC_DB"
    else
        : > "$CDC_DB"
    fi
fi

# Helper: find array index for a given slot key
_cdc_get_index() {
    local target="${1,,}"
    local i
    for i in "${!SLOTS[@]}"; do
        if [ "${SLOTS[$i]}" = "$target" ]; then
            echo "$i"
            return 0
        fi
    done
    return 1
}

# Handle direct CLI argument (e.g., ". cdc.sh 0" or ". cdc.sh b")
if [ -n "$1" ]; then
    arg="${1,,}"
    case "$arg" in
        a)
            if [ ${#valid_paths[@]} -ge "$MAX_SLOTS" ]; then
                echo "List full (max $MAX_SLOTS slots). Delete one first."
            elif printf "%s\n" "${valid_paths[@]}" | grep -Fxq "$PWD"; then
                echo "Already saved: $PWD"
            else
                echo "$PWD" >> "$CDC_DB"
                echo "Added [${SLOTS[${#valid_paths[@]}]}]: $PWD"
            fi
            ;;
        *)
            idx=$(_cdc_get_index "$arg")
            if [ -n "$idx" ] && [ -n "${valid_paths[$idx]}" ]; then
                if cd "${valid_paths[$idx]}" 2>/dev/null; then
                    echo "-> $PWD"
                else
                    echo "Error: Cannot access ${valid_paths[$idx]}"
                fi
            else
                echo "Invalid or empty slot: $1"
            fi
            ;;
    esac
    unset -f _cdc_get_index
    return 0 2>/dev/null || exit 0
fi

# Interactive menu
echo "=== Quick Path Chooser ==="
[ "$cleaned" -gt 0 ] && echo "  (Cleaned $cleaned missing path(s))"

if [ ${#valid_paths[@]} -eq 0 ]; then
    echo "  (No paths saved yet)"
else
    for i in "${!valid_paths[@]}"; do
        echo "  [${SLOTS[$i]}] ${valid_paths[$i]}"
    done
fi
echo "--------------------------"
echo "  [a] Add current directory ($PWD)"
echo "  [d] Delete a saved path"
echo "  [q] Quit"
echo -n "Select: "

read -rsn1 key
echo "$key"
key="${key,,}"

case "$key" in
    a)
        if [ ${#valid_paths[@]} -ge "$MAX_SLOTS" ]; then
            echo "List full (max $MAX_SLOTS slots). Delete one first."
        elif printf "%s\n" "${valid_paths[@]}" | grep -Fxq "$PWD"; then
            echo "Already saved: $PWD"
        else
            echo "$PWD" >> "$CDC_DB"
            echo "Added [${SLOTS[${#valid_paths[@]}]}]: $PWD"
        fi
        ;;
    d)
        if [ ${#valid_paths[@]} -eq 0 ]; then
            echo "Nothing to delete."
        else
            echo -n "Enter slot key to delete: "
            read -rsn1 del_key
            echo "$del_key"
            del_idx=$(_cdc_get_index "$del_key")
            if [ -n "$del_idx" ] && [ -n "${valid_paths[$del_idx]}" ]; then
                unset 'valid_paths[$del_idx]'
                if [ ${#valid_paths[@]} -gt 0 ]; then
                    printf "%s\n" "${valid_paths[@]}" > "$CDC_DB"
                else
                    : > "$CDC_DB"
                fi
                echo "Removed slot ${del_key,,}."
            else
                echo "Invalid or empty slot."
            fi
        fi
        ;;
    q|$'\e')
        echo "Cancelled."
        ;;
    *)
        idx=$(_cdc_get_index "$key")
        if [ -n "$idx" ] && [ -n "${valid_paths[$idx]}" ]; then
            if cd "${valid_paths[$idx]}" 2>/dev/null; then
                echo "-> $PWD"
            else
                echo "Error: Cannot access ${valid_paths[$idx]}"
            fi
        else
            echo "Invalid or empty slot: $key"
        fi
        ;;
esac

unset -f _cdc_get_index

echo "usage: . cdc"

