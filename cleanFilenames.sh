#!/data/data/com.termux/files/usr/bin/bash

recursive=0
auto_yes=0
include_hidden=0
force_regex=0
declare -a patterns

show_help() {
  cat << 'EOF'
Usage: clean_names.sh [OPTIONS] [FILTERS/DIRECTORIES...]

Strip trailing duplicate/version suffixes like " (1)", " (2)", or "-v3"
before the file extension (or end of filename).

Options:
  -r, --recursive   Recursively scan subdirectories
  -y, --yes         Skip the confirmation prompt and rename immediately
      --hidden      Include hidden files and directories (starting with .)
      --regex       Force all filters to be treated as extended regular expressions
  -h, --help        Show this help message and exit

Filter Matching:
  - By default, filters with regex syntax (^, $, +, |, \, (), {}, .*) are
    auto-detected as extended regular expressions; others use shell globs.
  - Use --regex to force regex matching even for simple patterns (e.g., 'v[0-9]').
    (Quote regex filters so the shell does not expand them first.)

Examples:
  clean_names.sh
  clean_names.sh *.webp
  clean_names.sh '^images.*\.webp$'
  clean_names.sh --regex 'v[0-9]'
  clean_names.sh -r '.*-v[0-9]+\.sh$'
  clean_names.sh -r --hidden -y ./downloads
EOF
}

# Auto-detect whether a filter string looks like a regex rather than a shell glob
is_regex() {
  local pat="$1"
  if [ "$force_regex" -eq 1 ]; then
    return 0
  fi
  # Anchors (^, $), regex quantifiers/grouping/alternation (+, |, (), {}), escapes (\), or .*
  if [[ "$pat" =~ (^\^|\$$|\+|\||\(|\)|\{|\}|\\|\.\*) ]]; then
    return 0
  fi
  return 1
}

# Parse options
while [ $# -gt 0 ]; do
  case "$1" in
    -r|--recursive)
      recursive=1
      shift
      ;;
    -y|--yes)
      auto_yes=1
      shift
      ;;
    --hidden)
      include_hidden=1
      shift
      ;;
    --regex)
      force_regex=1
      shift
      ;;
    -h|--help)
      show_help
      exit 0
      ;;
    --)
      shift
      patterns+=("$@")
      break
      ;;
    -*)
      echo "Unknown option: $1" >&2
      echo "Run with --help for usage." >&2
      exit 1
      ;;
    *)
      patterns+=("$1")
      shift
      ;;
  esac
done

declare -a candidate_files
declare -a search_dirs
declare -a name_filters
declare -a explicit_files

# Gather candidate files (all files in scope, then apply glob/regex filters uniformly)
if [ "$recursive" -eq 1 ]; then
  if [ ${#patterns[@]} -eq 0 ]; then
    if [ "$include_hidden" -eq 1 ]; then
      while IFS= read -r -d '' f; do
        candidate_files+=("$f")
      done < <(find . -type f -print0)
    else
      while IFS= read -r -d '' f; do
        candidate_files+=("$f")
      done < <(find . -not -path '*/.*' -type f -print0)
    fi
  else
    # Separate directory arguments from filename filters
    for pat in "${patterns[@]}"; do
      if [ -d "$pat" ]; then
        search_dirs+=("$pat")
      else
        name_filters+=("${pat#./}")
      fi
    done

    [ ${#search_dirs[@]} -eq 0 ] && search_dirs=(".")

    for sdir in "${search_dirs[@]}"; do
      if [ "$include_hidden" -eq 1 ]; then
        while IFS= read -r -d '' f; do
          candidate_files+=("$f")
        done < <(find "$sdir" -type f -print0)
      else
        while IFS= read -r -d '' f; do
          candidate_files+=("$f")
        done < <(find "$sdir" -not -path '*/.*' -type f -print0)
      fi
    done
  fi
else
  if [ ${#patterns[@]} -gt 0 ]; then
    for pat in "${patterns[@]}"; do
      if [ -e "$pat" ] && [ ! -d "$pat" ]; then
        explicit_files+=("$pat")
      elif [ -d "$pat" ]; then
        shopt -s nullglob
        [ "$include_hidden" -eq 1 ] && shopt -s dotglob
        for f in "$pat"/*; do
          [ -f "$f" ] && explicit_files+=("$f")
        done
        shopt -u nullglob dotglob
      else
        name_filters+=("$pat")
      fi
    done

    candidate_files+=("${explicit_files[@]}")

    # If there are unmatched globs or regex filters, scan current dir files to test against them
    if [ ${#name_filters[@]} -gt 0 ]; then
      shopt -s nullglob
      [ "$include_hidden" -eq 1 ] && shopt -s dotglob
      for f in *; do
        [ -f "$f" ] && candidate_files+=("$f")
      done
      shopt -u nullglob dotglob
    fi
  else
    shopt -s nullglob
    [ "$include_hidden" -eq 1 ] && shopt -s dotglob
    for f in *; do
      [ -f "$f" ] && candidate_files+=("$f")
    done
    shopt -u nullglob dotglob
  fi
fi

# Filter candidate files if name_filters exist
declare -a targets
declare -A seen_candidates

for f in "${candidate_files[@]}"; do
  [ -f "$f" ] || continue
  norm_f="${f#./}"
  [[ -n "${seen_candidates[$norm_f]}" ]] && continue
  seen_candidates["$norm_f"]=1

  if [ ${#name_filters[@]} -eq 0 ]; then
    targets+=("$f")
  else
    base=$(basename "$f")
    matched=0
    for nf in "${name_filters[@]}"; do
      if is_regex "$nf"; then
        if [[ "$base" =~ $nf ]]; then
          matched=1
          break
        fi
      else
        # Standard shell glob match
        if [[ "$base" == $nf ]]; then
          matched=1
          break
        fi
      fi
    done
    [ "$matched" -eq 1 ] && targets+=("$f")
  fi
done

declare -a old_names
declare -a new_names
declare -A queued_targets

# 1. Scan and preview all evaluated files
echo "Scanning for files to clean..."
echo "----------------------------------------"

for file in "${targets[@]}"; do
  [ -f "$file" ] || continue

  dir=$(dirname "$file")
  base=$(basename "$file")

  # Skip hidden files unless --hidden was passed
  if [ "$include_hidden" -eq 0 ] && [[ "$base" == .* ]]; then
    continue
  fi

  # Strip " (1)", " (2)", or "-v1", "-v2", "-v3" before the extension (or end of name)
  cleaned_base=$(printf '%s\n' "$base" | sed -E 's/( \([0-9]+\)|-[vV][0-9]+)(\.[^.]+)?$/\2/')

  if [ "$base" != "$cleaned_base" ]; then
    if [ "$dir" = "." ] && [[ "$file" != ./* ]]; then
      cleaned="$cleaned_base"
    else
      cleaned="$dir/$cleaned_base"
    fi

    # Normalize key for duplicate tracking
    norm_key="${cleaned#./}"

    if [ -e "$cleaned" ]; then
      echo "SKIP (target exists): '$file'"
    elif [[ -n "${queued_targets[$norm_key]}" ]]; then
      echo "SKIP (duplicate target queued): '$file'  -->  '$cleaned'"
    else
      echo "WILL RENAME: '$file'  -->  '$cleaned'"
      old_names+=("$file")
      new_names+=("$cleaned")
      queued_targets["$norm_key"]=1
    fi
  fi
done

echo "----------------------------------------"

# Exit if nothing needs to be renamed
if [ ${#old_names[@]} -eq 0 ]; then
  echo "No matching files to rename."
  exit 0
fi

# 2. Repeat a clean summary of ONLY the actual changes before asking
echo "Summary of changes to be applied (${#old_names[@]} file(s)):"
for i in "${!old_names[@]}"; do
  echo "  [${i}] '${old_names[$i]}'  -->  '${new_names[$i]}'"
done
echo "----------------------------------------"

if [ "$auto_yes" -eq 1 ]; then
  confirm="y"
else
  read -r -p "Proceed with renaming these ${#old_names[@]} file(s)? (y/N): " confirm
  confirm="${confirm:-n}"
fi

if [[ "$confirm" =~ ^[Yy]([Ee][Ss])?$ ]]; then
  for i in "${!old_names[@]}"; do
    mv -n "${old_names[$i]}" "${new_names[$i]}"
    echo "Renamed: '${old_names[$i]}' -> '${new_names[$i]}'"
  done
  echo "Done!"
else
  echo "Operation cancelled. No files were changed."
fi
