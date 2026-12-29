
#!/data/data/com.termux/files/usr/bin/bash

declare -a old_names
declare -a new_names

# 1. Scan and preview changes
echo "Scanning for files to clean..."
echo "----------------------------------------"

for file in *; do
  [ -f "$file" ] || continue

  # Strip " (1)", " (2)", etc. before the extension (or end of name)
  cleaned=$(echo "$file" | sed -E 's/ \([0-9]+\)(\.[^.]+)?$/\1/')

  if [ "$file" != "$cleaned" ]; then
    if [ -e "$cleaned" ]; then
      echo "SKIP (target exists): '$file'"
    else
      echo "WILL RENAME: '$file'  -->  '$cleaned'"
      old_names+=("$file")
      new_names+=("$cleaned")
    fi
  fi
done

echo "----------------------------------------"

# Exit if nothing needs to be renamed
if [ ${#old_names[@]} -eq 0 ]; then
  echo "No matching files to rename."
  exit 0
fi

# 2. Ask for confirmation
echo "Found ${#old_names[@]} file(s) ready to rename."
read -p "Proceed with renaming? (y/n): " confirm

if [[ "$confirm" =~ ^[Yy]$ ]]; then
  for i in "${!old_names[@]}"; do
    mv -n "${old_names[$i]}" "${new_names[$i]}"
    echo "Renamed: '${old_names[$i]}' -> '${new_names[$i]}'"
  done
  echo "Done!"
else
  echo "Operation cancelled. No files were changed."
fi
