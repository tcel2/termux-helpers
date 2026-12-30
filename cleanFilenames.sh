#!/data/data/com.termux/files/usr/bin/bash

recursive=0
auto_yes=0
include_hidden=0
force_regex=0
listen_mode=0
declare -a patterns

show_help() {
  cat << 'EOF'
Usage: clean_names.sh [OPTIONS] [FILTERS/DIRECTORIES...]

Strip trailing duplicate/version suffixes like " (1)", " (2)", or "-v3"
before the file extension (or end of filename).

Options:
  -r, --recursive   Recursively scan subdirectories
  -y, --yes         Skip the confirmation prompt and rename immediately
  -l, --listen      Continuously watch and rename matching files every 3 seconds
                    (requires at least one filename filter)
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
  clean_names.sh -l '*.webp' ./downloads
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
    -l|--listen)
      listen_mode=1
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

# Validate filter requirement in listener mode before entering loop
if [ "$listen_mode" -eq 1 ]; then
  has_filter=0
  for pat in "${patterns[@]}"; do
    if [ ! -d "$pat" ]; then
      has_filter=1
      break
    fi
  done
  if [ "$has_filter" -eq 0 ]; then
    echo "Error: -l / --listen requires at least one filename filter." >&2
    echo "Example: clean_names.sh -l '*.webp' [DIR]" >&2
    exit 1
  fi
fi

run_cleanup() {
  local is_listener="$1"
  local -a candidate_files
  local -a search_dirs
  local -a name_filters
  local -a explicit_files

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
          search_dirs+=("$pat")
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

      if [ ${#search_dirs[@]} -gt 0 ] && [ ${#name_filters[@]} -gt 0 ]; then
        # When both directories and filters are provided, evaluate files inside those directories
        candidate_files+=("${explicit_files[@]}")
      else
        candidate_files+=("${explicit_files[@]}")

        # If there are unmatched globs or regex filters and no target dir specified, scan current dir
        if [ ${#name_filters[@]} -gt 0 ] && [ ${#search_dirs[@]} -eq 0 ]; then
          shopt -s nullglob
          [ "$include_hidden" -eq 1 ] && shopt -s dotglob
          for f in *; do
            [ -f "$f" ] && candidate_files+=("$f")
          done
          shopt -u nullglob dotglob
        fi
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
  local -a targets
  local -A seen_candidates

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

  local -a old_names
  local -a new_names
  local -A queued_targets

  # 1. Scan and preview all evaluated files
  if [ "$is_listener" -eq 0 ]; then
    echo "Scanning for files to clean..."
    echo "----------------------------------------"
  fi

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
        [ "$is_listener" -eq 0 ] && echo "SKIP (target exists): '$file'"
      elif [[ -n "${queued_targets[$norm_key]}" ]]; then
        [ "$is_listener" -eq 0 ] && echo "SKIP (duplicate target queued): '$file'  -->  '$cleaned'"
      else
        [ "$is_listener" -eq 0 ] && echo "WILL RENAME: '$file'  -->  '$cleaned'"
        old_names+=("$file")
        new_names+=("$cleaned")
        queued_targets["$norm_key"]=1
      fi
    fi
  done

  if [ "$is_listener" -eq 0 ]; then
    echo "----------------------------------------"
  fi

  # Exit/return if nothing needs to be renamed
  if [ ${#old_names[@]} -eq 0 ]; then
    if [ "$is_listener" -eq 0 ]; then
      echo "No matching files to rename."
    fi
    return 0
  fi

  if [ "$is_listener" -eq 1 ]; then
    for i in "${!old_names[@]}"; do
      if mv -n "${old_names[$i]}" "${new_names[$i]}"; then
        echo "[$(date '+%H:%M:%S')] Renamed: '${old_names[$i]}' -> '${new_names[$i]}'"
      fi
    done
    return 0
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
}

if [ "$listen_mode" -eq 1 ]; then
  echo "Listening for matching files every 3s... (Press Ctrl+C to stop)"
  trap 'echo ""; echo "Listener stopped."; exit 0' INT TERM
  while true; do
    run_cleanup 1
    sleep 3
  done
else
  run_cleanup 0
fi
