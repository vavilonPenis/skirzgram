#!/usr/bin/env python3
"""SkirzGram — the real edits.

Unlike apply.py (which only drops helper functions into a type), this script
rewrites the call sites themselves, against the exact upstream text of
TELEGRAM_TAG. Every replacement is checked for a unique match before it is
written; a miss aborts the file rather than producing a half-patched build.

    py tools/edits.py --repo C:\\src\\Telegram-iOS
    py tools/edits.py --repo C:\\src\\Telegram-iOS --check

Anchor text was taken from release-13.2. If the tag moves, this reports which
replacement no longer matches and prints the expected snippet, which is exactly
what a human needs to re-anchor it.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = Path(__file__).resolve().parent / "edits.json"


def count(haystack: str, needle: str) -> int:
    return haystack.count(needle)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()

    repo = args.repo.resolve()
    if not (repo / "submodules").is_dir():
        print(f"not a Telegram-iOS checkout: {repo}")
        return 2

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    applied = skipped = failed = 0

    for entry in manifest["edits"]:
        target = repo / entry["file"]
        label = entry["name"]

        if not target.exists():
            print(f"[miss] {label}: {entry['file']} not present")
            failed += 1
            continue

        text = target.read_text(encoding="utf-8", errors="replace")
        find = entry["find"]
        replace = entry["replace"]

        if entry.get("guard") and entry["guard"] in text:
            print(f"[skip] {label}: already patched")
            skipped += 1
            continue

        hits = count(text, find)
        if hits != 1:
            print(f"[miss] {label}: anchor matched {hits} times in {target.name}")
            if args.verbose:
                print("---- expected ----")
                print(find)
                print("------------------")
            failed += 1
            continue

        updated = text.replace(find, replace, 1)

        for helper in entry.get("helpers", []):
            if helper["marker"] in updated:
                continue
            anchor = helper["anchor"]
            if count(updated, anchor) != 1:
                print(f"[miss] {label}: helper anchor matched {count(updated, anchor)} times")
                failed += 1
                updated = None
                break
            block = helper["text"].rstrip()
            if helper.get("position") == "before":
                updated = updated.replace(anchor, block + "\n\n" + anchor, 1)
            else:
                updated = updated.replace(anchor, anchor + "\n" + block, 1)

        if updated is None:
            continue

        if not args.check:
            target.write_text(updated, encoding="utf-8")
        print(f"[ok]   {label} -> {entry['file'].rsplit('/', 1)[-1]}")
        applied += 1

    print()
    print(f"applied {applied}  skipped {skipped}  failed {failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
