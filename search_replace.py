#!/usr/bin/env python3
"""Strict single-match multi-line search and replace tool."""

import argparse
import re
import sys
from pathlib import Path

BLOCK_RE = re.compile(
    r"^<<<<<<< SEARCH\r?\n(.*?)\r?\n=======\r?\n(.*?)\r?\n>>>>>>> REPLACE$",
    re.MULTILINE | re.DOTALL,
)


def apply_pairs(content: str, pairs: list[tuple[str, str]], label: str) -> str:
    for idx, (search, replace) in enumerate(pairs, start=1):
        if not search:
            raise ValueError(f"Empty SEARCH block #{idx} for {label}")
        count = content.count(search)
        if count == 0:
            raise ValueError(f"SEARCH block #{idx} not found in {label}")
        if count > 1:
            raise ValueError(
                f"SEARCH block #{idx} matched {count} times in {label} (ambiguous)"
            )
        content = content.replace(search, replace, 1)
    return content


def parse_spec(spec_text: str, label: str) -> list[tuple[str, str]]:
    matches = list(BLOCK_RE.finditer(spec_text))
    if not matches:
        raise ValueError(f"Incomplete or empty SEARCH/REPLACE spec for {label}")
    return [(m.group(1), m.group(2)) for m in matches]


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Strict exact-once multi-line search and replace."
    )
    parser.add_argument("target", help="Target file to modify")
    parser.add_argument("--spec-file", help="File containing <<<<<<< SEARCH blocks")
    parser.add_argument("--search", help="Literal search string (if not using --spec-file)")
    parser.add_argument("--replace", help="Literal replacement string")
    parser.add_argument("--dry-run", action="store_true", help="Validate without writing")
    parser.add_argument(
        "-i", "--in-place", action="store_true", help="Overwrite target file in place"
    )
    args = parser.parse_args()

    target = Path(args.target)
    if not target.is_file() or target.is_symlink():
        sys.exit(f"Error: Target file {args.target} not found or is a symlink.")

    try:
        if args.spec_file:
            spec_text = Path(args.spec_file).read_text(encoding="utf-8")
            pairs = parse_spec(spec_text, target.name)
        elif args.search is not None and args.replace is not None:
            pairs = [(args.search, args.replace)]
        else:
            sys.exit("Error: Provide --spec-file or both --search and --replace.")

        content = target.read_text(encoding="utf-8")
        updated = apply_pairs(content, pairs, target.name)
    except ValueError as err:
        sys.exit(f"Error: {err}")

    if args.dry_run:
        sys.exit(0)

    if args.in_place:
        target.write_text(updated, encoding="utf-8")
    else:
        sys.stdout.write(updated)


if __name__ == "__main__":
    main()
