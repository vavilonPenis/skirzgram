#!/usr/bin/env python3
"""SkirzGram — add `import SkirzUI` to the four files edits.py rewrites.

Kept separate from edits.py so the ordering is obvious: imports first, then the
call sites. Idempotent. Reports every file it touches.

    py tools/imports.py --repo C:\\src\\Telegram-iOS
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MANIFEST = HERE / "anchors.json"


def ensure_import(text: str, module: str = "SkirzUI") -> str:
    needle = f"import {module}"
    if needle in text.split("\n\t")[0] and needle in text[:4000]:
        return text
    if needle in text[:4000]:
        return text
    lines = text.split("\n")
    last = -1
    for index, line in enumerate(lines[:200]):
        if line.strip().startswith("import "):
            last = index
    if last < 0:
        return needle + "\n" + text
    lines.insert(last + 1, needle)
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    repo = args.repo.resolve()
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    touched = skipped = failed = 0

    for rel in manifest["imports"]:
        path = repo / rel
        if not path.exists():
            print(f"[miss] {rel}")
            failed += 1
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        if "import SkirzUI" in text[:4000]:
            print(f"[skip] {path.name}: already imported")
            skipped += 1
            continue
        if not args.check:
            path.write_text(ensure_import(text), encoding="utf-8")
        print(f"[ok]   {path.name}")
        touched += 1

    print()
    print(f"imported {touched}  skipped {skipped}  failed {failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
